import 'dart:convert';

import 'package:domainguard/core/models/policy_models.dart';
import 'package:domainguard/core/services/platform_client.dart';
import 'package:domainguard/core/services/policy_engine_service.dart';
import 'package:domainguard/core/services/policy_store.dart';
import 'package:domainguard/core/services/vpn_protection_client.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeEngineService extends PolicyEngineService {
  _FakeEngineService({this.failSnapshot = false});
  bool failSnapshot;

  @override
  Future<EngineStatusSnapshot> initialize() async =>
      const EngineStatusSnapshot(pythonStarted: true, initialized: true);

  @override
  Future<EngineStatusSnapshot> syncSnapshot(
    Map<String, dynamic> snapshot,
  ) async {
    if (failSnapshot) {
      return const EngineStatusSnapshot(
        pythonStarted: true,
        initialized: true,
        snapshotLoaded: false,
        lastError: 'INVALID_SNAPSHOT: Test rejection',
      );
    }
    return const EngineStatusSnapshot(
      pythonStarted: true,
      initialized: true,
      snapshotLoaded: true,
    );
  }
}

class _FakeVpnClient extends VpnProtectionClient {
  _FakeVpnClient({this.permissionGranted = true});
  bool permissionGranted;
  bool running = false;

  @override
  Stream<Map<dynamic, dynamic>> get eventStream => const Stream.empty();

  @override
  Future<VpnStatusSnapshot> getStatus() async => VpnStatusSnapshot(
    state: running ? ProtectionState.protected : ProtectionState.disabled,
    permissionGranted: permissionGranted,
    serviceRunning: running,
  );

  @override
  Future<VpnStatusSnapshot> startVpn() async {
    if (!permissionGranted) {
      return const VpnStatusSnapshot(
        state: ProtectionState.permissionRequired,
        permissionGranted: false,
        serviceRunning: false,
      );
    }
    running = true;
    return const VpnStatusSnapshot(
      state: ProtectionState.protected,
      permissionGranted: true,
      serviceRunning: true,
    );
  }

  @override
  Future<VpnStatusSnapshot> stopVpn() async {
    running = false;
    return VpnStatusSnapshot(
      state: ProtectionState.stopped,
      permissionGranted: permissionGranted,
      serviceRunning: false,
    );
  }

  @override
  Future<List<Map<dynamic, dynamic>>> getRecentNativeEvents() async => const [];
}

class _FakePlatformClient extends PlatformClient {
  _FakePlatformClient({
    this.savedJson,
    this.permissions = const NativePermissionStatus(
      vpn: PermissionGrantState.denied,
    ),
  });

  String? savedJson;
  NativePermissionStatus permissions;

  @override
  Future<String?> loadUserState() async => savedJson;

  @override
  Future<void> saveUserState(String json) async {
    savedJson = json;
  }

  @override
  Future<NativePermissionStatus> getPermissionStatus() async => permissions;
}

void main() {
  test(
    'Fresh installation starts with all protection OFF and valid empty snapshot',
    () async {
      final platform = _FakePlatformClient();
      final store = PolicyStore(
        engineService: _FakeEngineService(),
        vpnClient: _FakeVpnClient(permissionGranted: false),
        platformClient: platform,
      );

      await store.initializeAndSync();

      expect(store.protectionState, ProtectionState.disabled);
      expect(store.isProtectionSwitchOn, isFalse);
      expect(store.websiteRestrictionsEnabled, isFalse);
      expect(store.intentGuardEnabled, isFalse);
      expect(store.totalActiveRestrictions, 0);

      final snapshot = store.buildPythonSnapshot();
      expect(snapshot['rules'], isEmpty);
      expect(snapshot['schedules'], isEmpty);
      expect(platform.savedJson, isNotNull);
    },
  );

  test(
    'Existing installation preserves active policies across migration',
    () async {
      final existingPayload = jsonEncode({
        'websiteRestrictionsEnabled': true,
        'intentGuardEnabled': true,
        'domainRules': [
          {
            'id': 'dom_custom',
            'domain': 'example.org',
            'action': 'BLOCK',
            'timing': 'ALWAYS',
            'categoryId': 'social',
            'enabled': true,
            'notes': 'User rule',
          },
        ],
      });
      final platform = _FakePlatformClient(savedJson: existingPayload);
      final store = PolicyStore(
        engineService: _FakeEngineService(),
        vpnClient: _FakeVpnClient(),
        platformClient: platform,
      );

      await store.initializeAndSync();

      expect(store.websiteRestrictionsEnabled, isTrue);
      expect(store.intentGuardEnabled, isTrue);
      expect(store.domainRules.length, 1);
      expect(store.domainRules.first.domain, 'example.org');
      expect(store.domainRules.first.enabled, isTrue);

      final snapshot = store.buildPythonSnapshot();
      final rules = snapshot['rules'] as List;
      expect(rules.length, 1);
      expect(rules.first['target'], 'example.org');
      expect(rules.first.containsKey('schedule_id'), isFalse);
    },
  );

  test(
    'Invalid snapshot fails closed without reporting protection active',
    () async {
      final store = PolicyStore(
        engineService: _FakeEngineService(failSnapshot: true),
        vpnClient: _FakeVpnClient(permissionGranted: true),
        platformClient: _FakePlatformClient(),
      );

      await store.initializeAndSync();
      await store.toggleProtection(true);

      expect(store.protectionState, ProtectionState.error);
      expect(store.isProtectionSwitchOn, isFalse);
      expect(store.protectionError, contains('INVALID_SNAPSHOT'));
    },
  );

  test(
    'Enabling and disabling protection transitions states accurately',
    () async {
      final vpn = _FakeVpnClient(permissionGranted: true);
      final store = PolicyStore(
        engineService: _FakeEngineService(),
        vpnClient: vpn,
        platformClient: _FakePlatformClient(
          permissions: const NativePermissionStatus(
            vpn: PermissionGrantState.granted,
          ),
        ),
      );

      await store.initializeAndSync();
      expect(store.protectionState, ProtectionState.disabled);

      await store.toggleProtection(true);
      expect(store.protectionState, ProtectionState.protected);
      expect(store.isProtectionSwitchOn, isTrue);

      await store.toggleProtection(false);
      expect(store.protectionState, ProtectionState.stopped);
      expect(store.isProtectionSwitchOn, isFalse);
    },
  );

  test(
    'Legacy app settings persist but are excluded from Python snapshots',
    () async {
      final legacyRestrictions = [
        {
          'packageName': 'org.mozilla.firefox',
          'appName': 'Firefox',
          'networkBlocked': true,
          'launchRestricted': true,
        },
      ];
      final platform = _FakePlatformClient(
        savedJson: jsonEncode({
          'appRestrictionsEnabled': true,
          'appRestrictions': legacyRestrictions,
        }),
      );
      final store = PolicyStore(
        engineService: _FakeEngineService(),
        vpnClient: _FakeVpnClient(),
        platformClient: platform,
      );

      await store.initializeAndSync();

      final snapshot = store.buildPythonSnapshot();
      expect(
        (snapshot['rules'] as List).every(
          (rule) => !{'APP_NETWORK', 'APP_LAUNCH'}.contains(rule['rule_type']),
        ),
        isTrue,
      );
      final persisted = jsonDecode(platform.savedJson!) as Map<String, dynamic>;
      expect(persisted['appRestrictions'], legacyRestrictions);
    },
  );
}
