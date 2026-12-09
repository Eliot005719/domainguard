import 'package:flutter/services.dart';

import '../models/policy_models.dart';

class VpnStatusSnapshot {
  const VpnStatusSnapshot({
    required this.state,
    required this.permissionGranted,
    required this.serviceRunning,
    this.error,
    this.blockedCount = 0,
    this.allowedCount = 0,
  });

  final ProtectionState state;
  final bool permissionGranted;
  final bool serviceRunning;
  final String? error;
  final int blockedCount;
  final int allowedCount;

  factory VpnStatusSnapshot.fromMap(Map<dynamic, dynamic> map) {
    final wire = (map['state'] as String?) ?? 'disabled';
    final state = switch (wire) {
      'permission_required' => ProtectionState.permissionRequired,
      'starting' => ProtectionState.starting,
      'protected' => ProtectionState.protected,
      'error' => ProtectionState.error,
      'stopped' => ProtectionState.stopped,
      _ => ProtectionState.disabled,
    };
    return VpnStatusSnapshot(
      state: state,
      permissionGranted: map['permissionGranted'] == true,
      serviceRunning: map['serviceRunning'] == true,
      error: map['error'] as String?,
      blockedCount: (map['blockedCount'] as int?) ?? 0,
      allowedCount: (map['allowedCount'] as int?) ?? 0,
    );
  }
}

/// Bridge to native Android [DomainGuardVpnService] via MethodChannel & EventChannel.
class VpnProtectionClient {
  static const MethodChannel _control =
      MethodChannel('com.example.domainguard/vpn_control');
  static const EventChannel _events =
      EventChannel('com.example.domainguard/vpn_events');

  Stream<Map<dynamic, dynamic>> get eventStream =>
      _events.receiveBroadcastStream().cast<Map<dynamic, dynamic>>();

  Future<VpnStatusSnapshot> getStatus() async {
    try {
      final map = await _control.invokeMapMethod<String, dynamic>('getVpnStatus');
      if (map == null) {
        return const VpnStatusSnapshot(
          state: ProtectionState.error,
          permissionGranted: false,
          serviceRunning: false,
          error: 'Empty response from native VPN control.',
        );
      }
      return VpnStatusSnapshot.fromMap(map);
    } on MissingPluginException {
      return const VpnStatusSnapshot(
        state: ProtectionState.error,
        permissionGranted: false,
        serviceRunning: false,
        error: 'Native VPN service is unavailable on this platform.',
      );
    } on PlatformException catch (e) {
      return VpnStatusSnapshot(
        state: ProtectionState.error,
        permissionGranted: false,
        serviceRunning: false,
        error: e.message ?? 'Failed to query VPN status.',
      );
    }
  }

  Future<VpnStatusSnapshot> startVpn() async {
    try {
      final map = await _control.invokeMapMethod<String, dynamic>('startVpn');
      if (map == null) {
        return const VpnStatusSnapshot(
          state: ProtectionState.error,
          permissionGranted: false,
          serviceRunning: false,
          error: 'Empty response when starting VPN.',
        );
      }
      return VpnStatusSnapshot.fromMap(map);
    } on MissingPluginException {
      return const VpnStatusSnapshot(
        state: ProtectionState.error,
        permissionGranted: false,
        serviceRunning: false,
        error: 'Native VPN service is unavailable on this platform.',
      );
    } on PlatformException catch (e) {
      return VpnStatusSnapshot(
        state: ProtectionState.error,
        permissionGranted: false,
        serviceRunning: false,
        error: e.message ?? 'Failed to start VPN.',
      );
    }
  }

  Future<VpnStatusSnapshot> stopVpn() async {
    try {
      final map = await _control.invokeMapMethod<String, dynamic>('stopVpn');
      if (map == null) {
        return const VpnStatusSnapshot(
          state: ProtectionState.stopped,
          permissionGranted: false,
          serviceRunning: false,
        );
      }
      return VpnStatusSnapshot.fromMap(map);
    } on MissingPluginException {
      return const VpnStatusSnapshot(
        state: ProtectionState.stopped,
        permissionGranted: false,
        serviceRunning: false,
      );
    } on PlatformException catch (e) {
      return VpnStatusSnapshot(
        state: ProtectionState.error,
        permissionGranted: false,
        serviceRunning: false,
        error: e.message ?? 'Failed to stop VPN.',
      );
    }
  }

  Future<List<Map<dynamic, dynamic>>> getRecentNativeEvents() async {
    try {
      final list = await _control.invokeListMethod<dynamic>('getRecentNativeEvents');
      if (list == null) return const [];
      return list.whereType<Map<dynamic, dynamic>>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> clearNativeEvents() async {
    try {
      await _control.invokeMethod<bool>('clearNativeEvents');
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }
}
