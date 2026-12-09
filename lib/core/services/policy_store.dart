import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/policy_models.dart';
import 'platform_client.dart';
import 'policy_engine_service.dart';
import 'vpn_protection_client.dart';

/// Central local-first policy state store with versioned persistence and migration.
class PolicyStore extends ChangeNotifier {
  PolicyStore({
    PolicyEngineService? engineService,
    VpnProtectionClient? vpnClient,
    PlatformClient? platformClient,
  })  : _engineService = engineService ?? PolicyEngineService(),
        _vpnClient = vpnClient ?? VpnProtectionClient(),
        _platformClient = platformClient ?? PlatformClient() {
    _seedDefaultsOff();
  }

  static const int currentSchemaVersion = 1;

  final PolicyEngineService _engineService;
  final VpnProtectionClient _vpnClient;
  final PlatformClient _platformClient;
  StreamSubscription<Map<dynamic, dynamic>>? _vpnSubscription;

  PolicyEngineService get engineService => _engineService;
  PlatformClient get platformClient => _platformClient;

  EngineStatusSnapshot _engineStatus = const EngineStatusSnapshot();
  EngineStatusSnapshot get engineStatus => _engineStatus;

  // Native VPN protection state (OFF by default on fresh install)
  ProtectionState _protectionState = ProtectionState.disabled;
  ProtectionState get protectionState => _protectionState;

  String? _protectionError;
  String? get protectionError => _protectionError;

  bool _vpnServiceRunning = false;
  bool get vpnServiceRunning => _vpnServiceRunning;

  // Live Android permissions
  NativePermissionStatus _permissionStatus = NativePermissionStatus.initial;
  NativePermissionStatus get permissionStatus => _permissionStatus;

  bool get vpnPermissionGranted =>
      _permissionStatus.vpn == PermissionGrantState.granted;

  // Module toggles — ALL OFF by default on first install.
  bool _websiteRestrictionsEnabled = false;
  bool get websiteRestrictionsEnabled => _websiteRestrictionsEnabled;

  bool _intentGuardEnabled = false;
  bool get intentGuardEnabled => _intentGuardEnabled;

  // Security & preferences
  bool _pinConfigured = false;
  bool get pinConfigured => _pinConfigured;
  String? _pinCode;

  bool _biometricEnabled = false;
  bool get biometricEnabled => _biometricEnabled;

  bool _strictModeEnabled = false;
  bool get strictModeEnabled => _strictModeEnabled;

  bool _notificationsEnabled = true;
  bool get notificationsEnabled => _notificationsEnabled;

  bool _blockAlertsEnabled = true;
  bool get blockAlertsEnabled => _blockAlertsEnabled;

  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  // Collections
  final List<PolicyCategory> _categories = [];
  List<PolicyCategory> get categories => List.unmodifiable(_categories);

  final List<PolicySchedule> _schedules = [];
  List<PolicySchedule> get schedules => List.unmodifiable(_schedules);

  final List<DomainRule> _domainRules = [];
  List<DomainRule> get domainRules => List.unmodifiable(_domainRules);

  final List<KeywordRule> _keywordRules = [];
  List<KeywordRule> get keywordRules => List.unmodifiable(_keywordRules);

  // Kept opaque so upgrading does not erase app settings saved by older builds.
  bool _legacyAppRestrictionsEnabled = false;
  List<dynamic> _legacyAppRestrictions = [];

  final List<ActivityEvent> _activityEvents = [];
  List<ActivityEvent> get activityEvents => List.unmodifiable(_activityEvents);

  bool get isProtectionSwitchOn =>
      _protectionState == ProtectionState.protected ||
      _protectionState == ProtectionState.starting;

  int get activeDomainRuleCount => _websiteRestrictionsEnabled
      ? _domainRules.where((r) => r.enabled).length
      : 0;

  int get activeKeywordRuleCount => _intentGuardEnabled
      ? _keywordRules.where((r) => r.enabled).length
      : 0;

  int get totalActiveRestrictions =>
      activeDomainRuleCount + activeKeywordRuleCount;

  int get totalBlockedEvents =>
      _activityEvents.where((e) => e.decision == 'BLOCK').length;

  int get recordedEventCount =>
      _activityEvents.where((e) => e.isRecorded).length;

  int get demoEventCount =>
      _activityEvents.where((e) => !e.isRecorded).length;

  /// Initialize persisted state (with migration), Python engine, permissions, and VPN status.
  Future<void> initializeAndSync() async {
    _isSyncing = true;
    notifyListeners();

    await _loadAndMigratePersistedState();
    await refreshPermissions();

    _engineStatus = await _engineService.initialize();
    if (_engineStatus.initialized) {
      _engineStatus = await _engineService.syncSnapshot(buildPythonSnapshot());
    }

    _subscribeToVpnEvents();
    final vpnStatus = await _vpnClient.getStatus();
    _applyVpnSnapshot(vpnStatus);

    final nativeEvents = await _vpnClient.getRecentNativeEvents();
    for (final raw in nativeEvents.reversed) {
      _ingestNativeEvent(raw, notify: false);
    }

    _isSyncing = false;
    notifyListeners();
  }

  /// Re-checks native Android permissions (called on startup and app resume).
  Future<void> refreshPermissions() async {
    _permissionStatus = await _platformClient.getPermissionStatus();
    notifyListeners();
  }

  Future<PermissionGrantState> requestVpnPermission() async {
    final result = await _platformClient.requestVpnPermission();
    await refreshPermissions();
    return result;
  }

  void _subscribeToVpnEvents() {
    if (_vpnSubscription != null) return;
    _vpnSubscription = _vpnClient.eventStream.listen(
      (event) {
        final type = event['type'] as String?;
        final payload = event['payload'];
        if (payload is! Map) return;
        if (type == 'status') {
          _applyVpnSnapshot(VpnStatusSnapshot.fromMap(payload));
        } else if (type == 'dns_event') {
          _ingestNativeEvent(payload, notify: true);
        }
      },
      onError: (_) {},
    );
  }

  void _applyVpnSnapshot(VpnStatusSnapshot snapshot) {
    _protectionState = snapshot.state;
    _vpnServiceRunning = snapshot.serviceRunning;
    _protectionError = snapshot.error;
    _permissionStatus = NativePermissionStatus(
      vpn: snapshot.permissionGranted
          ? PermissionGrantState.granted
          : _permissionStatus.vpn,
    );
    notifyListeners();
  }

  void _ingestNativeEvent(Map<dynamic, dynamic> raw, {required bool notify}) {
    final id = (raw['id'] as String?) ??
        'vpn_${DateTime.now().microsecondsSinceEpoch}';
    if (_activityEvents.any((e) => e.id == id)) return;
    final tsRaw = raw['timestamp'] as String?;
    final timestamp = tsRaw != null
        ? (DateTime.tryParse(tsRaw)?.toLocal() ?? DateTime.now())
        : DateTime.now();
    final event = ActivityEvent(
      id: id,
      timestamp: timestamp,
      eventType: PolicyEventType.dnsQuery,
      subject: (raw['subject'] as String?) ?? 'unknown',
      decision: (raw['decision'] as String?) ?? 'ALLOW',
      reason: (raw['reason'] as String?) ?? 'Evaluated by Python engine',
      sourceApp: raw['sourceApp'] as String?,
      isRecorded: true,
    );
    _activityEvents.insert(0, event);
    if (_activityEvents.length > 150) {
      _activityEvents.removeLast();
    }
    if (notify) notifyListeners();
  }

  @override
  void dispose() {
    _vpnSubscription?.cancel();
    super.dispose();
  }

  Future<void> syncPolicySnapshot() async {
    _isSyncing = true;
    notifyListeners();
    _engineStatus = await _engineService.syncSnapshot(buildPythonSnapshot());
    if (_engineStatus.lastError != null && isProtectionSwitchOn) {
      // Fail closed: stop VPN if snapshot became invalid while running.
      await _vpnClient.stopVpn();
      _protectionState = ProtectionState.error;
      _protectionError = _engineStatus.lastError;
      _vpnServiceRunning = false;
    }
    _isSyncing = false;
    notifyListeners();
  }

  /// Builds a validated policy snapshot for Python.
  ///
  /// When all modules are disabled, explicitly returns an empty inactive snapshot.
  Map<String, dynamic> buildPythonSnapshot() {
    final enabledCategoryIds =
        _categories.where((c) => c.enabled).map((c) => c.id).toSet();
    final scheduleIds = _schedules.map((s) => s.id).toSet();

    final rules = <Map<String, dynamic>>[
      if (_websiteRestrictionsEnabled)
        ..._domainRules
            .where((r) =>
                r.enabled &&
                enabledCategoryIds.contains(r.categoryId) &&
                (r.timing == RuleTiming.always ||
                    (r.scheduleId != null && scheduleIds.contains(r.scheduleId))))
            .map((r) => r.toPythonRule()),
      if (_intentGuardEnabled)
        ..._keywordRules
            .where((r) =>
                r.enabled &&
                enabledCategoryIds.contains(r.categoryId) &&
                (r.timing == RuleTiming.always ||
                    (r.scheduleId != null && scheduleIds.contains(r.scheduleId))))
            .map((r) => r.toPythonRule()),
    ];

    final activeSchedules = rules.isEmpty
        ? const <Map<String, dynamic>>[]
        : _schedules.map((s) => s.toPythonSchedule()).toList();

    return {
      'schedules': activeSchedules,
      'rules': rules,
    };
  }

  /// Evaluates a live event through the embedded Python engine and records the decision.
  Future<({ActivityEvent? event, String? error})> evaluateLiveEvent({
    required PolicyEventType eventType,
    required String subject,
    String? sourceApp,
  }) async {
    if (!_engineStatus.snapshotLoaded) {
      await initializeAndSync();
    }
    final res = await _engineService.evaluate(
      eventType: eventType,
      subject: subject,
      sourceApp: sourceApp,
    );
    if (res.decision == null) {
      return (event: null, error: res.error ?? 'Evaluation failed');
    }
    final d = res.decision!;
    final event = ActivityEvent(
      id: 'rec_${DateTime.now().microsecondsSinceEpoch}',
      timestamp: DateTime.now(),
      eventType: eventType,
      subject: (d['subject'] as String?) ?? subject,
      decision: (d['decision'] as String?) ?? 'ALLOW',
      reason: (d['reason'] as String?) ?? 'Evaluated by Python engine',
      sourceApp: d['source_app'] as String?,
      isRecorded: true,
    );
    _activityEvents.insert(0, event);
    notifyListeners();
    return (event: event, error: null);
  }

  /// Master DNS protection toggle with fail-closed snapshot validation.
  Future<void> toggleProtection(bool enable) async {
    if (!enable) {
      final status = await _vpnClient.stopVpn();
      _applyVpnSnapshot(status);
      return;
    }

    _protectionState = ProtectionState.starting;
    _protectionError = null;
    notifyListeners();

    if (!_engineStatus.initialized) {
      _engineStatus = await _engineService.initialize();
    }
    if (_engineStatus.initialized) {
      _engineStatus = await _engineService.syncSnapshot(buildPythonSnapshot());
    }
    if (!_engineStatus.snapshotLoaded || _engineStatus.lastError != null) {
      _protectionState = ProtectionState.error;
      _protectionError =
          _engineStatus.lastError ?? 'Policy snapshot validation failed.';
      notifyListeners();
      return;
    }

    final status = await _vpnClient.startVpn();
    _applyVpnSnapshot(status);
    await refreshPermissions();
  }

  Future<void> setWebsiteRestrictionsEnabled(bool value) async {
    _websiteRestrictionsEnabled = value;
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  Future<void> setIntentGuardEnabled(bool value) async {
    _intentGuardEnabled = value;
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  // Domain rules CRUD
  Future<void> addDomainRule(DomainRule rule) async {
    _domainRules.insert(0, rule);
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  Future<void> updateDomainRule(DomainRule updated) async {
    final idx = _domainRules.indexWhere((r) => r.id == updated.id);
    if (idx != -1) {
      _domainRules[idx] = updated;
      notifyListeners();
      await _persistState();
      await syncPolicySnapshot();
    }
  }

  Future<void> deleteDomainRule(String id) async {
    _domainRules.removeWhere((r) => r.id == id);
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  // Keyword rules CRUD
  Future<void> addKeywordRule(KeywordRule rule) async {
    _keywordRules.insert(0, rule);
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  Future<void> updateKeywordRule(KeywordRule updated) async {
    final idx = _keywordRules.indexWhere((r) => r.id == updated.id);
    if (idx != -1) {
      _keywordRules[idx] = updated;
      notifyListeners();
      await _persistState();
      await syncPolicySnapshot();
    }
  }

  Future<void> deleteKeywordRule(String id) async {
    _keywordRules.removeWhere((r) => r.id == id);
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  // Categories CRUD
  Future<void> addCategory(PolicyCategory category) async {
    _categories.add(category);
    notifyListeners();
    await _persistState();
  }

  Future<void> toggleCategory(String id, bool enabled) async {
    final idx = _categories.indexWhere((c) => c.id == id);
    if (idx != -1) {
      _categories[idx] = _categories[idx].copyWith(enabled: enabled);
      notifyListeners();
      await _persistState();
      await syncPolicySnapshot();
    }
  }

  // Schedules CRUD
  Future<void> addSchedule(PolicySchedule schedule) async {
    _schedules.add(schedule);
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  Future<void> toggleSchedule(String id, bool enabled) async {
    final idx = _schedules.indexWhere((s) => s.id == id);
    if (idx != -1) {
      _schedules[idx] = _schedules[idx].copyWith(enabled: enabled);
      notifyListeners();
      await _persistState();
      await syncPolicySnapshot();
    }
  }

  Future<void> deleteSchedule(String id) async {
    _schedules.removeWhere((s) => s.id == id);
    for (var i = 0; i < _domainRules.length; i++) {
      if (_domainRules[i].scheduleId == id) {
        _domainRules[i] = _domainRules[i].copyWith(
          timing: RuleTiming.always,
          clearSchedule: true,
        );
      }
    }
    for (var i = 0; i < _keywordRules.length; i++) {
      if (_keywordRules[i].scheduleId == id) {
        _keywordRules[i] = _keywordRules[i].copyWith(
          timing: RuleTiming.always,
          clearSchedule: true,
        );
      }
    }
    notifyListeners();
    await _persistState();
    await syncPolicySnapshot();
  }

  // Security & settings
  void configurePin(String pin) {
    _pinCode = pin;
    _pinConfigured = true;
    notifyListeners();
    _persistState();
  }

  bool verifyPin(String pin) => _pinCode == pin;

  void removePin() {
    _pinCode = null;
    _pinConfigured = false;
    _biometricEnabled = false;
    notifyListeners();
    _persistState();
  }

  void setBiometricEnabled(bool value) {
    _biometricEnabled = value;
    notifyListeners();
    _persistState();
  }

  void setStrictModeEnabled(bool value) {
    _strictModeEnabled = value;
    notifyListeners();
    _persistState();
  }

  void setNotificationsEnabled(bool value) {
    _notificationsEnabled = value;
    notifyListeners();
    _persistState();
  }

  void setBlockAlertsEnabled(bool value) {
    _blockAlertsEnabled = value;
    notifyListeners();
    _persistState();
  }

  void clearDemoActivity() {
    _activityEvents.removeWhere((e) => !e.isRecorded);
    notifyListeners();
  }

  void clearAllActivity() {
    _activityEvents.clear();
    _vpnClient.clearNativeEvents();
    notifyListeners();
  }

  String categoryName(String categoryId) {
    return _categories
        .firstWhere(
          (c) => c.id == categoryId,
          orElse: () => const PolicyCategory(
            id: 'custom',
            name: 'Uncategorized',
            description: '',
          ),
        )
        .name;
  }

  String scheduleName(String? scheduleId) {
    if (scheduleId == null) return 'Permanent';
    return _schedules
        .firstWhere(
          (s) => s.id == scheduleId,
          orElse: () => const PolicySchedule(
            id: '',
            name: 'Unknown Schedule',
            windows: [],
          ),
        )
        .name;
  }

  /// Versioned migration & persistence loader.
  Future<void> _loadAndMigratePersistedState() async {
    final rawJson = await _platformClient.loadUserState();
    if (rawJson == null || rawJson.trim().isEmpty) {
      // Fresh installation: keep all protection OFF defaults and persist v1.
      await _persistState();
      return;
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        applyMigratedState(decoded);
        final savedVersion = (decoded['schemaVersion'] as int?) ?? 0;
        if (savedVersion < currentSchemaVersion) {
          await _persistState();
        }
      }
    } catch (_) {
      // Corrupted persisted state: fail closed to OFF defaults.
      _seedDefaultsOff();
      await _persistState();
    }
  }

  /// Applies a persisted JSON map with safe migration for missing fields.
  @visibleForTesting
  void applyMigratedState(Map<String, dynamic> data) {
    _websiteRestrictionsEnabled =
        (data['websiteRestrictionsEnabled'] as bool?) ?? false;
    _intentGuardEnabled = (data['intentGuardEnabled'] as bool?) ?? false;
    _legacyAppRestrictionsEnabled =
        (data['appRestrictionsEnabled'] as bool?) ?? false;
    _strictModeEnabled = (data['strictModeEnabled'] as bool?) ?? false;
    _notificationsEnabled = (data['notificationsEnabled'] as bool?) ?? true;
    _blockAlertsEnabled = (data['blockAlertsEnabled'] as bool?) ?? true;

    final rawDomains = data['domainRules'];
    if (rawDomains is List) {
      _domainRules
        ..clear()
        ..addAll(
          rawDomains.whereType<Map>().map(
                (m) => DomainRule(
                  id: (m['id'] as String?) ??
                      'dom_${DateTime.now().microsecondsSinceEpoch}',
                  domain: (m['domain'] as String?) ?? '',
                  action: m['action'] == 'ALLOW'
                      ? RuleAction.allow
                      : RuleAction.block,
                  timing: m['timing'] == 'SCHEDULED'
                      ? RuleTiming.scheduled
                      : RuleTiming.always,
                  scheduleId: m['scheduleId'] as String?,
                  categoryId: (m['categoryId'] as String?) ?? 'custom',
                  enabled: (m['enabled'] as bool?) ?? false,
                  notes: (m['notes'] as String?) ?? '',
                ),
              ),
        );
    }

    final rawKeywords = data['keywordRules'];
    if (rawKeywords is List) {
      _keywordRules
        ..clear()
        ..addAll(
          rawKeywords.whereType<Map>().map(
                (m) => KeywordRule(
                  id: (m['id'] as String?) ??
                      'kw_${DateTime.now().microsecondsSinceEpoch}',
                  keyword: (m['keyword'] as String?) ?? '',
                  matchMode: switch (m['matchMode']) {
                    'EXACT' => KeywordMatchMode.exact,
                    'WORD' => KeywordMatchMode.word,
                    _ => KeywordMatchMode.contains,
                  },
                  action: m['action'] == 'ALLOW'
                      ? RuleAction.allow
                      : RuleAction.block,
                  timing: m['timing'] == 'SCHEDULED'
                      ? RuleTiming.scheduled
                      : RuleTiming.always,
                  scheduleId: m['scheduleId'] as String?,
                  categoryId: (m['categoryId'] as String?) ?? 'custom',
                  enabled: (m['enabled'] as bool?) ?? false,
                  notes: (m['notes'] as String?) ?? '',
                ),
              ),
        );
    }

    final rawApps = data['appRestrictions'];
    _legacyAppRestrictions = rawApps is List ? rawApps : [];
  }

  Future<void> _persistState() async {
    final payload = {
      'schemaVersion': currentSchemaVersion,
      'websiteRestrictionsEnabled': _websiteRestrictionsEnabled,
      'intentGuardEnabled': _intentGuardEnabled,
      'appRestrictionsEnabled': _legacyAppRestrictionsEnabled,
      'appRestrictions': _legacyAppRestrictions,
      'strictModeEnabled': _strictModeEnabled,
      'notificationsEnabled': _notificationsEnabled,
      'blockAlertsEnabled': _blockAlertsEnabled,
      'domainRules': _domainRules
          .map((r) => {
                'id': r.id,
                'domain': r.domain,
                'action': r.action == RuleAction.allow ? 'ALLOW' : 'BLOCK',
                'timing':
                    r.timing == RuleTiming.scheduled ? 'SCHEDULED' : 'ALWAYS',
                'scheduleId': r.scheduleId,
                'categoryId': r.categoryId,
                'enabled': r.enabled,
                'notes': r.notes,
              })
          .toList(),
      'keywordRules': _keywordRules
          .map((k) => {
                'id': k.id,
                'keyword': k.keyword,
                'matchMode': switch (k.matchMode) {
                  KeywordMatchMode.exact => 'EXACT',
                  KeywordMatchMode.contains => 'CONTAINS',
                  KeywordMatchMode.word => 'WORD',
                },
                'action': k.action == RuleAction.allow ? 'ALLOW' : 'BLOCK',
                'timing':
                    k.timing == RuleTiming.scheduled ? 'SCHEDULED' : 'ALWAYS',
                'scheduleId': k.scheduleId,
                'categoryId': k.categoryId,
                'enabled': k.enabled,
                'notes': k.notes,
              })
          .toList(),
    };
    await _platformClient.saveUserState(jsonEncode(payload));
  }

  /// Fresh-install defaults: ALL protection modules and rules start OFF/inactive.
  void _seedDefaultsOff() {
    _protectionState = ProtectionState.disabled;
    _websiteRestrictionsEnabled = false;
    _intentGuardEnabled = false;

    _categories
      ..clear()
      ..addAll(const [
        PolicyCategory(
          id: 'social',
          name: 'Social Media',
          description: 'Social feeds, forums, and short-form video networks.',
        ),
        PolicyCategory(
          id: 'entertainment',
          name: 'Entertainment',
          description: 'Video streaming and media portals.',
        ),
        PolicyCategory(
          id: 'gaming',
          name: 'Gaming',
          description: 'Game storefronts and multiplayer portals.',
        ),
        PolicyCategory(
          id: 'shopping',
          name: 'Shopping',
          description: 'E-commerce marketplaces and impulse retail.',
        ),
        PolicyCategory(
          id: 'productivity',
          name: 'Productivity',
          description: 'Reference, work tools, and allowed knowledge bases.',
        ),
      ]);

    _schedules
      ..clear()
      ..addAll(const [
        PolicySchedule(
          id: 'sched_work_hours',
          name: 'Workday Focus',
          timezone: 'UTC',
          windows: [
            ScheduleWindowModel(
              weekdays: {0, 1, 2, 3, 4},
              startHour: 9,
              startMinute: 0,
              endHour: 17,
              endMinute: 30,
            ),
          ],
          enabled: false,
        ),
        PolicySchedule(
          id: 'sched_night_curfew',
          name: 'Night Curfew',
          timezone: 'UTC',
          windows: [
            ScheduleWindowModel(
              weekdays: {0, 1, 2, 3, 4, 5, 6},
              startHour: 22,
              startMinute: 30,
              endHour: 6,
              endMinute: 30,
            ),
          ],
          enabled: false,
        ),
      ]);

    _domainRules
      ..clear()
      ..addAll(const [
        DomainRule(
          id: 'dom_youtube',
          domain: 'youtube.com',
          action: RuleAction.block,
          timing: RuleTiming.always,
          categoryId: 'entertainment',
          enabled: false,
          notes: 'Block YouTube and all subdomains.',
        ),
        DomainRule(
          id: 'dom_reddit',
          domain: 'reddit.com',
          action: RuleAction.block,
          timing: RuleTiming.always,
          categoryId: 'social',
          enabled: false,
          notes: 'Block Reddit and all subdomains.',
        ),
        DomainRule(
          id: 'dom_example',
          domain: 'example.com',
          action: RuleAction.block,
          timing: RuleTiming.always,
          categoryId: 'custom',
          enabled: false,
          notes: 'Test domain restriction.',
        ),
        DomainRule(
          id: 'dom_google',
          domain: 'google.com',
          action: RuleAction.allow,
          timing: RuleTiming.always,
          categoryId: 'productivity',
          enabled: false,
          notes: 'Explicitly allowed domain.',
        ),
      ]);

    _keywordRules
      ..clear()
      ..addAll(const [
        KeywordRule(
          id: 'kw_shorts',
          keyword: 'shorts',
          matchMode: KeywordMatchMode.word,
          action: RuleAction.block,
          timing: RuleTiming.always,
          categoryId: 'entertainment',
          enabled: false,
          notes: 'Block short-form video search intent.',
        ),
        KeywordRule(
          id: 'kw_restricted_term',
          keyword: 'configured restricted term',
          matchMode: KeywordMatchMode.exact,
          action: RuleAction.block,
          timing: RuleTiming.always,
          categoryId: 'social',
          enabled: false,
          notes: 'Exact-match IntentGuard policy template.',
        ),
      ]);

    _activityEvents.clear();
  }
}
