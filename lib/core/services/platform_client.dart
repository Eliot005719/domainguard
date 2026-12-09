import 'package:flutter/services.dart';

enum PermissionGrantState { granted, denied, unavailable }

class NativePermissionStatus {
  const NativePermissionStatus({
    required this.vpn,
  });

  final PermissionGrantState vpn;

  static const NativePermissionStatus initial = NativePermissionStatus(
    vpn: PermissionGrantState.denied,
  );

  static PermissionGrantState parseState(Object? value) {
    return switch (value) {
      'granted' => PermissionGrantState.granted,
      'unavailable' => PermissionGrantState.unavailable,
      _ => PermissionGrantState.denied,
    };
  }
}

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.packageName,
    required this.appName,
    required this.isSystemApp,
    this.iconPng,
  });

  final String packageName;
  final String appName;
  final bool isSystemApp;
  final Uint8List? iconPng;
}

/// Bridge to Android PackageManager, Permission checks, and SharedPreferences.
class PlatformClient {
  static const MethodChannel _channel =
      MethodChannel('com.example.domainguard/platform');

  Future<({List<InstalledAppInfo> apps, String? error})> getInstalledApps() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('getInstalledApps');
      if (raw == null) return (apps: const <InstalledAppInfo>[], error: null);
      final apps = <InstalledAppInfo>[];
      for (final item in raw) {
        if (item is Map) {
          final pkg = item['packageName'] as String?;
          final name = item['appName'] as String?;
          final icon = item['iconPng'];
          if (pkg != null && pkg.isNotEmpty) {
            apps.add(
              InstalledAppInfo(
                packageName: pkg,
                appName: (name != null && name.isNotEmpty) ? name : pkg,
                isSystemApp: item['isSystemApp'] == true,
                iconPng: icon is Uint8List ? icon : null,
              ),
            );
          }
        }
      }
      return (apps: apps, error: null);
    } on MissingPluginException {
      return (
        apps: const <InstalledAppInfo>[],
        error: 'Installed app discovery is unavailable on this platform.',
      );
    } on PlatformException catch (e) {
      return (
        apps: const <InstalledAppInfo>[],
        error: e.message ?? 'Failed to query installed applications.',
      );
    }
  }

  Future<NativePermissionStatus> getPermissionStatus() async {
    try {
      final map =
          await _channel.invokeMapMethod<String, dynamic>('getPermissionStatus');
      if (map == null) return NativePermissionStatus.initial;
      return NativePermissionStatus(
        vpn: NativePermissionStatus.parseState(map['vpn']),
      );
    } on MissingPluginException {
      return const NativePermissionStatus(
        vpn: PermissionGrantState.unavailable,
      );
    } catch (_) {
      return NativePermissionStatus.initial;
    }
  }

  Future<PermissionGrantState> requestVpnPermission() async {
    try {
      final res = await _channel.invokeMethod<String>('requestVpnPermission');
      return NativePermissionStatus.parseState(res);
    } on MissingPluginException {
      return PermissionGrantState.unavailable;
    } catch (_) {
      return PermissionGrantState.denied;
    }
  }

  Future<String?> loadUserState() async {
    try {
      return await _channel.invokeMethod<String>('loadUserState');
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUserState(String json) async {
    try {
      await _channel.invokeMethod<bool>('saveUserState', {'json': json});
    } catch (_) {
      // Ignore on non-Android platforms.
    }
  }
}
