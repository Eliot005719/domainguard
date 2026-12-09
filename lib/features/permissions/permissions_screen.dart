import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/services/application_blocking_client.dart';
import '../../core/services/platform_client.dart';
import '../../core/services/policy_store_scope.dart';

class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);
    final perms = store.permissionStatus;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DgScreenHeader(
              title: 'Permissions',
              subtitle: 'System access required by active modules',
              showBack: true,
              actions: [
                DgSecondaryButton(
                  label: 'Refresh',
                  expanded: false,
                  onPressed: store.refreshPermissions,
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const DgNoticeBanner(
                    title: 'Permission Principles',
                    message:
                        'DomainGuard only requests permissions needed by modules you enable. All filtering and rule evaluation remain local to this device.',
                  ),
                  const SizedBox(height: 16),
                  _PermissionCard(
                    title: 'Local VPN Filtering',
                    moduleLabel: 'REQUIRED FOR WEBSITE & DNS RESTRICTIONS',
                    explanation:
                        'Establishes a local on-device VPN interface to inspect DNS queries against your rules. Encrypted HTTPS traffic payloads are not intercepted.',
                    state: perms.vpn,
                    grantLabel: 'Grant VPN Permission',
                    onGrant: () async {
                      final res = await store.requestVpnPermission();
                      if (context.mounted && res == PermissionGrantState.denied) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'VPN permission was denied. Grant it when ready to enable DNS filtering.',
                            ),
                          ),
                        );
                      }
                    },
                    onRetry: store.refreshPermissions,
                  ),
                  const SizedBox(height: 14),
                  const _ApplicationBlockingAccessCard(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplicationBlockingAccessCard extends StatefulWidget {
  const _ApplicationBlockingAccessCard();

  @override
  State<_ApplicationBlockingAccessCard> createState() =>
      _ApplicationBlockingAccessCardState();
}

class _ApplicationBlockingAccessCardState
    extends State<_ApplicationBlockingAccessCard>
    with WidgetsBindingObserver {
  final _client = ApplicationBlockingClient();
  late Future<ApplicationBlockingSnapshot> _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _status = _client.getSnapshot();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _status = _client.getSnapshot());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _openSettings() async {
    try {
      final opened = await _client.openAccessibilitySettings();
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open Accessibility settings.')),
        );
      }
    } on ApplicationBlockingException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ApplicationBlockingSnapshot>(
      future: _status,
      builder: (context, result) {
        final snapshot = result.data;
        final active = snapshot?.enforcementActive == true;
        final stateLabel = result.hasError
            ? 'Unavailable'
            : active
                ? 'Active'
                : snapshot?.accessibilityEnabled == true
                    ? 'Disconnected'
                    : result.connectionState == ConnectionState.waiting
                        ? 'Checking'
                        : 'Off';
        return DgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Application foreground detection',
                      style: AppTypography.title,
                    ),
                  ),
                  DgStatusBadge(
                    label: stateLabel,
                    tone: active ? DgStatusTone.allowed : DgStatusTone.warning,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'The user-authorized Accessibility service detects foreground application changes for timed app restrictions. It does not read screen content or force-stop applications.',
                style: AppTypography.bodySecondary,
              ),
              if (!active) ...[
                const SizedBox(height: 12),
                DgPrimaryButton(
                  label: 'Review Accessibility Settings',
                  onPressed: _openSettings,
                ),
              ],
              if (result.hasError) ...[
                const SizedBox(height: 8),
                Text(
                  'Could not read the native service status: ${result.error}',
                  style: AppTypography.bodySecondary.copyWith(
                    color: AppColors.blocked,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.title,
    required this.moduleLabel,
    required this.explanation,
    required this.state,
    required this.grantLabel,
    required this.onGrant,
    required this.onRetry,
  });

  final String title;
  final String moduleLabel;
  final String explanation;
  final PermissionGrantState state;
  final String grantLabel;
  final VoidCallback onGrant;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (String badgeText, DgStatusTone tone) = switch (state) {
      PermissionGrantState.granted => ('Granted', DgStatusTone.allowed),
      PermissionGrantState.denied => ('Denied', DgStatusTone.warning),
      PermissionGrantState.unavailable => ('Unavailable', DgStatusTone.blocked),
    };

    return DgCard(
      borderColor: state == PermissionGrantState.granted
          ? AppColors.border
          : AppColors.strongBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppTypography.title)),
              DgStatusBadge(label: badgeText, tone: tone),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            moduleLabel,
            style: AppTypography.label.copyWith(fontSize: 10),
          ),
          const SizedBox(height: 8),
          Text(explanation, style: AppTypography.bodySecondary),
          const SizedBox(height: 12),
          if (state == PermissionGrantState.granted)
            DgSecondaryButton(
              label: 'Re-check Status',
              onPressed: onRetry,
            )
          else if (state == PermissionGrantState.unavailable)
            DgSecondaryButton(
              label: 'Retry Check',
              onPressed: onRetry,
            )
          else
            Row(
              children: [
                Expanded(
                  child: DgPrimaryButton(
                    label: grantLabel,
                    onPressed: onGrant,
                  ),
                ),
                const SizedBox(width: 10),
                DgSecondaryButton(
                  label: 'Retry',
                  expanded: false,
                  onPressed: onRetry,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
