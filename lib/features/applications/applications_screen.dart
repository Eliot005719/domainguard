import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/services/application_blocking_client.dart';
import '../../core/services/platform_client.dart';

const _restrictionDurations = <Duration>[
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(hours: 1),
  Duration(hours: 2),
  Duration(hours: 4),
  Duration(hours: 8),
];

class ApplicationsScreen extends StatefulWidget {
  const ApplicationsScreen({super.key});

  @override
  State<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends State<ApplicationsScreen>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  final _platformClient = PlatformClient();
  final _blockingClient = ApplicationBlockingClient();
  List<InstalledAppInfo> _installedApps = [];
  ApplicationBlockingSnapshot? _snapshot;
  Duration _duration = const Duration(hours: 2);
  DateTime _now = DateTime.now();
  String _query = '';
  String? _error;
  bool _loading = true;
  Timer? _countdownTicker;
  Timer? _serviceStatusTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _serviceStatusTicker = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refreshEnforcementStatus(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTicker?.cancel();
    _serviceStatusTicker?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshEnforcementStatus() async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        _snapshot == null) {
      return;
    }
    try {
      final status = await _blockingClient.getServiceStatus();
      if (!mounted) return;
      setState(() {
        _snapshot = _snapshot?.withServiceStatus(
          accessibilityEnabled: status.accessibilityEnabled,
          serviceConnected: status.serviceConnected,
        );
      });
    } on ApplicationBlockingException catch (error) {
      if (!mounted) return;
      setState(() {
        _snapshot = _snapshot?.withServiceStatus(
          accessibilityEnabled: false,
          serviceConnected: false,
        );
        _error = error.toString();
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final appResult = await _platformClient.getInstalledApps();
    try {
      if (appResult.error == null) {
        final persistedState = await _platformClient.loadUserState();
        final legacyPackages = _legacyApplicationSelection(persistedState);
        if (legacyPackages != null) {
          final installedPackages = appResult.apps
              .map((app) => app.packageName)
              .toSet();
          await _blockingClient.migrateLegacySelectionOnce(
            legacyPackages.intersection(installedPackages),
          );
        }
      }
      final snapshot = await _blockingClient.getSnapshot();
      if (!mounted) return;
      setState(() {
        _installedApps = appResult.apps;
        _snapshot = snapshot;
        _error = appResult.error;
        _loading = false;
        _now = DateTime.now();
      });
    } on ApplicationBlockingException catch (error) {
      if (!mounted) return;
      setState(() {
        _installedApps = appResult.apps;
        _snapshot = null;
        _error = appResult.error ?? error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _toggleSelection(InstalledAppInfo app, bool selected) async {
    final current = _snapshot;
    if (current == null) return;
    final packages = {...current.selectedPackages};
    if (selected) {
      packages.add(app.packageName);
    } else {
      packages.remove(app.packageName);
    }
    try {
      final updated = await _blockingClient.setSelectedPackages(packages);
      if (mounted) setState(() => _snapshot = updated);
    } on ApplicationBlockingException catch (error) {
      if (mounted) _showMessage(error.toString());
    }
  }

  Future<void> _restrictSelected() async {
    final current = _snapshot;
    if (current == null) return;
    final activePackages = current.restrictions
        .where((r) => r.isActiveAt(_now))
        .map((r) => r.packageName)
        .toSet();
    final selectedApps = _installedApps
        .where(
          (app) =>
              current.selectedPackages.contains(app.packageName) &&
              !activePackages.contains(app.packageName),
        )
        .toList();
    if (selectedApps.isEmpty) {
      _showMessage(
        current.selectedPackages.isEmpty
            ? 'Select at least one installed application.'
            : 'Selected applications already have active restrictions.',
      );
      return;
    }
    try {
      final updated = await _blockingClient.restrictSelectedApps(
        applications: [
          for (final app in selectedApps)
            (packageName: app.packageName, appName: app.appName),
        ],
        duration: _duration,
      );
      if (mounted) {
        setState(() {
          _snapshot = updated;
          _now = DateTime.now();
        });
        if (!updated.enforcementActive) {
          _showMessage(
            'Restrictions saved, but foreground enforcement is not active.',
          );
        }
      }
    } on ApplicationBlockingException catch (error) {
      if (mounted) _showMessage(error.toString());
    }
  }

  Future<void> _recover(NativeApplicationRestriction restriction) async {
    final confirmed = await showDgConfirmDialog(
      context,
      title: 'Emergency recovery',
      message:
          'End the restriction for ${restriction.appName} now? This deliberate recovery action will be saved in the restriction history.',
      confirmLabel: 'Recover now',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      final updated = await _blockingClient.emergencyRecover(restriction.id);
      if (mounted) {
        setState(() {
          _snapshot = updated;
          _now = DateTime.now();
        });
      }
    } on ApplicationBlockingException catch (error) {
      if (mounted) _showMessage(error.toString());
    }
  }

  Future<void> _explainAndOpenAccessibilitySettings() async {
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Allow foreground detection'),
        content: const Text(
          'Android Accessibility access lets DomainGuard observe which app is in the foreground and show a restriction screen for apps you selected. DomainGuard does not read screen content, force-stop apps, or prevent access to Android settings. You can turn this service off at any time in Android Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (openSettings != true) return;
    try {
      final opened = await _blockingClient.openAccessibilitySettings();
      if (!opened && mounted) {
        _showMessage('Unable to open Android Accessibility settings.');
      }
    } on ApplicationBlockingException catch (error) {
      if (mounted) _showMessage(error.toString());
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final query = _query.toLowerCase();
    final apps = _installedApps.where((app) {
      return app.appName.toLowerCase().contains(query) ||
          app.packageName.toLowerCase().contains(query);
    }).toList();
    final restrictions = snapshot?.restrictions ?? const [];
    final activeRestrictions =
        restrictions
            .where((restriction) => restriction.isActiveAt(_now))
            .toList()
          ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
    final history =
        restrictions
            .where((restriction) => !restriction.isActiveAt(_now))
            .toList()
          ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt));
    final activePackages = activeRestrictions
        .map((restriction) => restriction.packageName)
        .toSet();

    return SafeArea(
      child: Column(
        children: [
          DgScreenHeader(
            title: 'Applications',
            subtitle: '${_installedApps.length} installed launchable apps',
            actions: [
              DgSecondaryButton(
                label: 'Refresh',
                expanded: false,
                onPressed: _loading ? null : _refresh,
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _EnforcementStatusCard(
                  snapshot: snapshot,
                  onEnable: _explainAndOpenAccessibilitySettings,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  DgNoticeBanner(
                    title: 'Application blocking status unavailable',
                    message: _error!,
                    tone: DgNoticeTone.error,
                    actionLabel: 'Retry',
                    onAction: _refresh,
                  ),
                ],
                const SizedBox(height: 16),
                DgSectionHeader(
                  title: snapshot?.enforcementActive == true
                      ? 'Currently restricted (${activeRestrictions.length})'
                      : 'Saved restrictions (${activeRestrictions.length})',
                ),
                const SizedBox(height: 8),
                if (activeRestrictions.isEmpty)
                  const DgEmptyState(
                    icon: Icons.lock_open_outlined,
                    title: 'No active timed restrictions',
                    subtitle:
                        'Select installed applications below and choose a duration to create a restriction.',
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < activeRestrictions.length;
                          index++
                        ) ...[
                          if (index > 0) const Divider(),
                          _RestrictionTile(
                            restriction: activeRestrictions[index],
                            now: _now,
                            enforced: snapshot?.enforcementActive == true,
                            onEmergencyRecover: () =>
                                _recover(activeRestrictions[index]),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 18),
                const DgSectionHeader(title: 'Installed applications'),
                const SizedBox(height: 8),
                DgSearchField(
                  controller: _searchController,
                  hint: 'Search by application name or package…',
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
                const SizedBox(height: 10),
                if (_loading)
                  const DgCard(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  )
                else if (apps.isEmpty)
                  DgEmptyState(
                    icon: Icons.apps_outlined,
                    title: _query.isEmpty
                        ? 'No launchable applications found'
                        : 'No matching applications',
                    subtitle: _query.isEmpty
                        ? 'Android did not return any launchable applications.'
                        : 'No installed app matched "$_query".',
                    actionLabel: 'Refresh',
                    onAction: _refresh,
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var index = 0; index < apps.length; index++) ...[
                          if (index > 0) const Divider(),
                          _InstalledApplicationTile(
                            app: apps[index],
                            selected:
                                snapshot?.selectedPackages.contains(
                                  apps[index].packageName,
                                ) ==
                                true,
                            restricted: activePackages.contains(
                              apps[index].packageName,
                            ),
                            enforced: snapshot?.enforcementActive == true,
                            onSelected: (value) =>
                                _toggleSelection(apps[index], value),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                _RestrictionDurationPicker(
                  duration: _duration,
                  onChanged: (duration) => setState(() => _duration = duration),
                ),
                const SizedBox(height: 10),
                DgPrimaryButton(
                  label:
                      'Restrict ${snapshot?.selectedPackages.length ?? 0} selected for ${_durationLabel(_duration)}',
                  icon: Icons.timer_outlined,
                  onPressed:
                      snapshot == null ||
                          snapshot.selectedPackages.isEmpty ||
                          _loading
                      ? null
                      : _restrictSelected,
                ),
                const SizedBox(height: 18),
                DgSectionHeader(
                  title: 'Expired & recovered (${history.length})',
                ),
                const SizedBox(height: 8),
                if (history.isEmpty)
                  const DgEmptyState(
                    icon: Icons.history,
                    title: 'No restriction history',
                    subtitle:
                        'Expired restrictions and deliberate emergency recoveries will appear here.',
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < history.length;
                          index++
                        ) ...[
                          if (index > 0) const Divider(),
                          _RestrictionHistoryTile(restriction: history[index]),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EnforcementStatusCard extends StatelessWidget {
  const _EnforcementStatusCard({
    required this.snapshot,
    required this.onEnable,
  });

  final ApplicationBlockingSnapshot? snapshot;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final connected = snapshot?.enforcementActive == true;
    final accessibilityEnabled = snapshot?.accessibilityEnabled == true;
    return DgCard(
      borderColor: connected
          ? AppColors.allowedBorder
          : AppColors.warningBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  connected
                      ? 'Foreground enforcement active'
                      : accessibilityEnabled
                      ? 'Service is not connected'
                      : 'Accessibility service is off',
                  style: AppTypography.title,
                ),
              ),
              DgStatusBadge(
                label: connected ? 'Active' : 'Not enforcing',
                tone: connected ? DgStatusTone.allowed : DgStatusTone.warning,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            connected
                ? 'Android is reporting foreground app changes to DomainGuard. Restrictions apply only while this user-authorized service remains connected.'
                : 'Timed restrictions can be saved, but apps are not currently being restricted. Enable and verify the service in Android Accessibility settings.',
            style: AppTypography.bodySecondary,
          ),
          if (!connected) ...[
            const SizedBox(height: 12),
            DgPrimaryButton(
              label: accessibilityEnabled
                  ? 'Open Accessibility Settings'
                  : 'Review and enable service',
              onPressed: onEnable,
            ),
          ],
        ],
      ),
    );
  }
}

class _InstalledApplicationTile extends StatelessWidget {
  const _InstalledApplicationTile({
    required this.app,
    required this.selected,
    required this.restricted,
    required this.enforced,
    required this.onSelected,
  });

  final InstalledAppInfo app;
  final bool selected;
  final bool restricted;
  final bool enforced;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final status = restricted
        ? (enforced ? 'Restricted' : 'Not enforced')
        : (selected ? 'Selected' : 'Installed');
    final tone = restricted && enforced
        ? DgStatusTone.blocked
        : restricted || selected
        ? DgStatusTone.warning
        : DgStatusTone.neutral;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
        leading: _ApplicationIcon(iconPng: app.iconPng),
        title: Text(app.appName, style: AppTypography.title),
        subtitle: Text(
          app.packageName,
          style: AppTypography.mono.copyWith(
            fontSize: 10,
            color: AppColors.secondaryInk,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DgStatusBadge(label: status, tone: tone),
            Checkbox(
              value: selected,
              onChanged: (value) => onSelected(value ?? false),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplicationIcon extends StatelessWidget {
  const _ApplicationIcon({required this.iconPng});

  final Uint8List? iconPng;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      height: 42,
      child: iconPng == null
          ? const Icon(Icons.android, color: AppColors.secondaryInk)
          : Image.memory(iconPng!, fit: BoxFit.contain),
    );
  }
}

class _RestrictionTile extends StatelessWidget {
  const _RestrictionTile({
    required this.restriction,
    required this.now,
    required this.enforced,
    required this.onEmergencyRecover,
  });

  final NativeApplicationRestriction restriction;
  final DateTime now;
  final bool enforced;
  final VoidCallback onEmergencyRecover;

  @override
  Widget build(BuildContext context) {
    final remaining = restriction.remainingAt(now);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(restriction.appName, style: AppTypography.title),
              ),
              DgStatusBadge(
                label: enforced ? 'Restricted' : 'Not enforced',
                tone: enforced ? DgStatusTone.blocked : DgStatusTone.warning,
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            restriction.packageName,
            style: AppTypography.mono.copyWith(fontSize: 10),
          ),
          const SizedBox(height: 10),
          Text(_countdownLabel(remaining), style: AppTypography.displayMedium),
          Text(
            'Until ${_formatExpiration(restriction.expiresAt)}',
            style: AppTypography.bodySecondary,
          ),
          const SizedBox(height: 6),
          DgDangerButton(
            label: 'Emergency recovery',
            icon: Icons.emergency_outlined,
            onPressed: onEmergencyRecover,
          ),
        ],
      ),
    );
  }
}

class _RestrictionHistoryTile extends StatelessWidget {
  const _RestrictionHistoryTile({required this.restriction});

  final NativeApplicationRestriction restriction;

  @override
  Widget build(BuildContext context) {
    final recovered = restriction.status == NativeRestrictionStatus.recovered;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(restriction.appName, style: AppTypography.title),
                Text(
                  restriction.packageName,
                  style: AppTypography.mono.copyWith(fontSize: 10),
                ),
                const SizedBox(height: 4),
                Text(
                  recovered && restriction.recoveredAt != null
                      ? 'Recovered ${_formatExpiration(restriction.recoveredAt!)}'
                      : 'Expired ${_formatExpiration(restriction.expiresAt)}',
                  style: AppTypography.bodySecondary,
                ),
              ],
            ),
          ),
          DgStatusBadge(
            label: recovered ? 'Recovered' : 'Expired',
            tone: DgStatusTone.neutral,
          ),
        ],
      ),
    );
  }
}

class _RestrictionDurationPicker extends StatelessWidget {
  const _RestrictionDurationPicker({
    required this.duration,
    required this.onChanged,
  });

  final Duration duration;
  final ValueChanged<Duration> onChanged;

  @override
  Widget build(BuildContext context) {
    return DgCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          const Expanded(
            child: Text('Restriction duration', style: AppTypography.title),
          ),
          DropdownButton<Duration>(
            value: duration,
            underline: const SizedBox.shrink(),
            items: [
              for (final option in _restrictionDurations)
                DropdownMenuItem(
                  value: option,
                  child: Text(_durationLabel(option)),
                ),
            ],
            onChanged: (value) {
              if (value != null) onChanged(value);
            },
          ),
        ],
      ),
    );
  }
}

String _durationLabel(Duration duration) {
  if (duration.inHours >= 1 && duration.inMinutes % 60 == 0) {
    return '${duration.inHours} h';
  }
  return '${duration.inMinutes} min';
}

String _countdownLabel(Duration remaining) {
  final totalSeconds = (remaining.inMilliseconds + 999) ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = totalSeconds % 3600 ~/ 60;
  final seconds = totalSeconds % 60;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')} remaining';
}

String _formatExpiration(DateTime time) {
  final local = time.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')} $hour:$minute';
}

Set<String>? _legacyApplicationSelection(String? persistedJson) {
  if (persistedJson == null || persistedJson.isEmpty) return null;
  try {
    final decoded = jsonDecode(persistedJson);
    if (decoded is! Map<String, dynamic>) return null;
    final restrictions = decoded['appRestrictions'];
    if (restrictions == null) return {};
    if (restrictions is! List) return null;
    return restrictions
        .whereType<Map>()
        .where((entry) {
          return entry['networkBlocked'] == true ||
              entry['launchRestricted'] == true;
        })
        .map((entry) => entry['packageName'])
        .whereType<String>()
        .where((packageName) => packageName.isNotEmpty)
        .toSet();
  } on FormatException {
    return null;
  }
}
