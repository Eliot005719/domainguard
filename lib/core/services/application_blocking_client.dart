import 'package:flutter/services.dart';

enum NativeRestrictionStatus { active, expired, recovered }

class NativeApplicationRestriction {
  const NativeApplicationRestriction({
    required this.id,
    required this.packageName,
    required this.appName,
    required this.startedAt,
    required this.expiresAt,
    required this.status,
    this.recoveredAt,
  });

  final String id;
  final String packageName;
  final String appName;
  final DateTime startedAt;
  final DateTime expiresAt;
  final NativeRestrictionStatus status;
  final DateTime? recoveredAt;

  bool isActiveAt(DateTime now) =>
      status == NativeRestrictionStatus.active &&
      !startedAt.isAfter(now) &&
      now.isBefore(expiresAt);

  Duration remainingAt(DateTime now) =>
      isActiveAt(now) ? expiresAt.difference(now) : Duration.zero;

  factory NativeApplicationRestriction.fromMap(Map<dynamic, dynamic> map) {
    final status = switch (map['status']) {
      'ACTIVE' => NativeRestrictionStatus.active,
      'RECOVERED' => NativeRestrictionStatus.recovered,
      _ => NativeRestrictionStatus.expired,
    };
    final recoveredAt = map['recoveredAtEpochMillis'];
    return NativeApplicationRestriction(
      id: map['id'] as String,
      packageName: map['packageName'] as String,
      appName: map['appName'] as String,
      startedAt: DateTime.fromMillisecondsSinceEpoch(
        map['startedAtEpochMillis'] as int,
      ),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        map['expiresAtEpochMillis'] as int,
      ),
      status: status,
      recoveredAt: recoveredAt is int
          ? DateTime.fromMillisecondsSinceEpoch(recoveredAt)
          : null,
    );
  }
}

class ApplicationBlockingSnapshot {
  const ApplicationBlockingSnapshot({
    required this.accessibilityEnabled,
    required this.serviceConnected,
    required this.selectedPackages,
    required this.restrictions,
  });

  final bool accessibilityEnabled;
  final bool serviceConnected;
  final Set<String> selectedPackages;
  final List<NativeApplicationRestriction> restrictions;

  bool get enforcementActive => accessibilityEnabled && serviceConnected;

  ApplicationBlockingSnapshot withServiceStatus({
    required bool accessibilityEnabled,
    required bool serviceConnected,
  }) => ApplicationBlockingSnapshot(
    accessibilityEnabled: accessibilityEnabled,
    serviceConnected: serviceConnected,
    selectedPackages: selectedPackages,
    restrictions: restrictions,
  );

  factory ApplicationBlockingSnapshot.fromMap(Map<String, dynamic> map) {
    final rawRestrictions = map['restrictions'];
    final rawSelectedPackages = map['selectedPackages'];
    return ApplicationBlockingSnapshot(
      accessibilityEnabled: map['accessibilityEnabled'] == true,
      serviceConnected: map['serviceConnected'] == true,
      selectedPackages: rawSelectedPackages is List
          ? rawSelectedPackages.whereType<String>().toSet()
          : const {},
      restrictions: rawRestrictions is List
          ? rawRestrictions
                .whereType<Map>()
                .map(NativeApplicationRestriction.fromMap)
                .toList()
          : const [],
    );
  }
}

class ApplicationBlockingClient {
  static const MethodChannel _channel = MethodChannel(
    'com.example.domainguard/app_blocking',
  );

  Future<ApplicationBlockingSnapshot> getSnapshot() async =>
      _readSnapshot('getApplicationBlockingState');

  Future<({bool accessibilityEnabled, bool serviceConnected})>
  getServiceStatus() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getApplicationBlockingServiceStatus',
      );
      if (map == null) {
        throw const ApplicationBlockingException(
          'EMPTY_RESPONSE',
          'Native application restriction service returned no status.',
        );
      }
      return (
        accessibilityEnabled: map['accessibilityEnabled'] == true,
        serviceConnected: map['serviceConnected'] == true,
      );
    } on PlatformException catch (error) {
      throw ApplicationBlockingException(error.code, error.message);
    } on MissingPluginException {
      throw const ApplicationBlockingException(
        'UNAVAILABLE',
        'Native application restriction service is unavailable on this platform.',
      );
    }
  }

  Future<ApplicationBlockingSnapshot> setSelectedPackages(
    Set<String> packageNames,
  ) async =>
      _readSnapshot('setSelectedApps', {'packageNames': packageNames.toList()});

  Future<ApplicationBlockingSnapshot> migrateLegacySelectionOnce(
    Set<String> packageNames,
  ) async => _readSnapshot('migrateLegacySelection', {
    'packageNames': packageNames.toList(),
  });

  Future<ApplicationBlockingSnapshot> restrictSelectedApps({
    required List<({String packageName, String appName})> applications,
    required Duration duration,
  }) async => _readSnapshot('restrictSelectedApps', {
    'applications': [
      for (final app in applications)
        {'packageName': app.packageName, 'appName': app.appName},
    ],
    'durationMillis': duration.inMilliseconds,
  });

  Future<ApplicationBlockingSnapshot> emergencyRecover(
    String restrictionId,
  ) async =>
      _readSnapshot('emergencyRecover', {'restrictionId': restrictionId});

  Future<bool> openAccessibilitySettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAccessibilitySettings') ??
          false;
    } on PlatformException catch (error) {
      throw ApplicationBlockingException(error.code, error.message);
    } on MissingPluginException {
      throw const ApplicationBlockingException(
        'UNAVAILABLE',
        'Native application restriction service is unavailable on this platform.',
      );
    }
  }

  Future<ApplicationBlockingSnapshot> _readSnapshot(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        method,
        arguments,
      );
      if (map == null) {
        throw const ApplicationBlockingException(
          'EMPTY_RESPONSE',
          'Native application restriction service returned no status.',
        );
      }
      return ApplicationBlockingSnapshot.fromMap(map);
    } on PlatformException catch (error) {
      throw ApplicationBlockingException(error.code, error.message);
    } on MissingPluginException {
      throw const ApplicationBlockingException(
        'UNAVAILABLE',
        'Native application restriction service is unavailable on this platform.',
      );
    }
  }
}

class ApplicationBlockingException implements Exception {
  const ApplicationBlockingException(this.code, this.message);

  final String code;
  final String? message;

  @override
  String toString() =>
      '$code: ${message ?? 'Application restriction request failed'}';
}
