import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/services/policy_store_scope.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _versionTapCount = 0;

  void _handleVersionTap() {
    _versionTapCount++;
    if (_versionTapCount >= 7) {
      _versionTapCount = 0;
      Navigator.of(context).pushNamed(AppRoutes.developerEngine);
      return;
    }
    if (_versionTapCount >= 5) {
      final remaining = 7 - _versionTapCount;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 1),
            content: Text(
              'Tap $remaining more time${remaining == 1 ? '' : 's'} for developer diagnostics.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);

    return SafeArea(
      child: Column(
        children: [
          const DgScreenHeader(
            title: 'Settings',
            subtitle: 'Preferences, privacy & protection controls',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const DgSectionHeader(title: 'General'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      DgToggleRow(
                        title: 'Notifications',
                        subtitle: 'Show alerts when protection status changes.',
                        value: store.notificationsEnabled,
                        onChanged: store.setNotificationsEnabled,
                      ),
                      const Divider(),
                      DgToggleRow(
                        title: 'Block Alerts',
                        subtitle: 'Notify when a website or rule blocks access.',
                        value: store.blockAlertsEnabled,
                        onChanged: store.notificationsEnabled
                            ? store.setBlockAlertsEnabled
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const DgSectionHeader(title: 'Privacy'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.verified_user_outlined,
                              size: 19,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Local Data & Privacy',
                                    style: AppTypography.title,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Policies and evaluation logs stay on this device. DomainGuard does not collect or upload browsing history.',
                                    style: AppTypography.bodySecondary.copyWith(
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      _NavRow(
                        icon: Icons.delete_outline,
                        title: 'Clear Local Activity Data',
                        subtitle: 'Remove recorded and sample activity entries',
                        onTap: () async {
                          final ok = await showDgConfirmDialog(
                            context,
                            title: 'Clear Local Activity Data',
                            message:
                                'Remove all activity entries from this device?',
                            confirmLabel: 'Clear',
                            destructive: true,
                          );
                          if (ok && context.mounted) {
                            store.clearAllActivity();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Local activity data cleared.'),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const DgSectionHeader(title: 'Protection'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _NavRow(
                        icon: Icons.lock_outline,
                        title: 'Security & PIN',
                        subtitle: store.pinConfigured
                            ? 'Session PIN configured'
                            : 'Configure session lock & permissions',
                        onTap: () =>
                            Navigator.of(context).pushNamed(AppRoutes.security),
                      ),
                      const Divider(),
                      _NavRow(
                        icon: Icons.vpn_lock_outlined,
                        title: 'Permissions',
                        subtitle: store.vpnPermissionGranted
                            ? 'VPN permission granted'
                            : 'Review and grant system permissions',
                        onTap: () =>
                            Navigator.of(context).pushNamed(AppRoutes.permissions),
                      ),
                      const Divider(),
                      DgToggleRow(
                        title: 'Strict Mode',
                        subtitle:
                            'Require confirmation before disabling protection or deleting rules.',
                        value: store.strictModeEnabled,
                        onChanged: store.setStrictModeEnabled,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const DgSectionHeader(title: 'Management'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _NavRow(
                        icon: Icons.folder_outlined,
                        title: 'Categories',
                        subtitle: 'Organize domain and keyword groups',
                        onTap: () =>
                            Navigator.of(context).pushNamed(AppRoutes.categories),
                      ),
                      const Divider(),
                      _NavRow(
                        icon: Icons.schedule_outlined,
                        title: 'Schedules',
                        subtitle: 'Weekly recurring and overnight rules',
                        onTap: () =>
                            Navigator.of(context).pushNamed(AppRoutes.schedules),
                      ),
                      const Divider(),
                      _NavRow(
                        icon: Icons.bar_chart_outlined,
                        title: 'Activity & Statistics',
                        subtitle: 'View blocked events and evaluation ledger',
                        onTap: () =>
                            Navigator.of(context).pushNamed(AppRoutes.activity),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const DgSectionHeader(title: 'About'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const DgLogoMark(size: 56),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'DomainGuard',
                                    style: AppTypography.title,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Personal website and access control on Android.',
                                    style: AppTypography.bodySecondary.copyWith(
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      InkWell(
                        onTap: _handleVersionTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Version', style: AppTypography.title),
                              Text(
                                '0.1.0+1',
                                style: AppTypography.mono.copyWith(
                                  color: AppColors.secondaryInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppColors.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.title),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.bodySecondary.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.secondaryInk,
            ),
          ],
        ),
      ),
    );
  }
}
