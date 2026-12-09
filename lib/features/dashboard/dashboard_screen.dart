import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/models/policy_models.dart';
import '../../core/services/policy_store_scope.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.onSwitchTab,
  });

  final ValueChanged<int> onSwitchTab;

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);
    final state = store.protectionState;

    return SafeArea(
      child: Column(
        children: [
          _DashboardHeader(
            onSettingsTap: () => onSwitchTab(4),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _ProtectionConsoleCard(
                  state: state,
                  switchValue: store.isProtectionSwitchOn,
                  protectionError: store.protectionError ?? store.engineStatus.lastError,
                  onToggle: (enable) async {
                    if (!enable && store.strictModeEnabled) {
                      final ok = await showDgConfirmDialog(
                        context,
                        title: 'Disable Protection',
                        message: 'Strict Mode is active. Turn off website protection?',
                        confirmLabel: 'Disable',
                        destructive: true,
                      );
                      if (!ok) return;
                    }
                    await store.toggleProtection(enable);
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DgStatTile(
                        label: 'Active Rules',
                        value: '${store.totalActiveRestrictions}',
                        sublabel: '${store.activeDomainRuleCount} domains · ${store.activeKeywordRuleCount} intent',
                        onTap: () => onSwitchTab(1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DgStatTile(
                        label: 'Blocked Events',
                        value: '${store.totalBlockedEvents}',
                        sublabel: store.recordedEventCount > 0
                            ? '${store.recordedEventCount} recorded · ${store.demoEventCount} demo'
                            : '${store.demoEventCount} demonstration events',
                        onTap: () => Navigator.of(context).pushNamed(AppRoutes.activity),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const DgSectionHeader(title: 'Console Modules'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      const DgTableHeader(leading: 'Policy Domain', trailing: 'Status'),
                      _ModuleStatusRow(
                        title: 'Website Restrictions',
                        subtitle: store.websiteRestrictionsEnabled
                            ? '${store.domainRules.where((r) => r.action == RuleAction.block && r.enabled).length} blocked · '
                                '${store.domainRules.where((r) => r.action == RuleAction.allow && r.enabled).length} allowed'
                            : 'Inactive (off by default)',
                        badgeLabel: store.websiteRestrictionsEnabled
                            ? '${store.activeDomainRuleCount} active'
                            : 'Off',
                        tone: store.websiteRestrictionsEnabled
                            ? DgStatusTone.inverse
                            : DgStatusTone.neutral,
                        onTap: () => onSwitchTab(1),
                      ),
                      const Divider(),
                      _ModuleStatusRow(
                        title: 'IntentGuard',
                        subtitle: store.intentGuardEnabled
                            ? 'Keyword query matching enabled'
                            : 'Inactive (off by default)',
                        badgeLabel: store.intentGuardEnabled ? 'On' : 'Off',
                        tone: store.intentGuardEnabled
                            ? DgStatusTone.inverse
                            : DgStatusTone.neutral,
                        onTap: () => onSwitchTab(2),
                      ),
                      const Divider(),
                      _ModuleStatusRow(
                        title: 'Application Blocking',
                        subtitle: 'Native service status is shown in Applications',
                        badgeLabel: 'Details',
                        tone: DgStatusTone.neutral,
                        onTap: () => onSwitchTab(3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                DgSectionHeader(
                  title: 'Secondary Consoles',
                  trailingLabel: 'View All',
                  onTrailingTap: () => Navigator.of(context).pushNamed(AppRoutes.activity),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _QuickNavCard(
                        icon: Icons.folder_outlined,
                        title: 'Categories',
                        meta: '${store.categories.where((c) => c.enabled).length}/${store.categories.length} active',
                        onTap: () => Navigator.of(context).pushNamed(AppRoutes.categories),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickNavCard(
                        icon: Icons.schedule_outlined,
                        title: 'Schedules',
                        meta: '${store.schedules.where((s) => s.enabled).length} active windows',
                        onTap: () => Navigator.of(context).pushNamed(AppRoutes.schedules),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickNavCard(
                        icon: Icons.bar_chart_outlined,
                        title: 'Activity',
                        meta: '${store.activityEvents.length} log entries',
                        onTap: () => Navigator.of(context).pushNamed(AppRoutes.activity),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickNavCard(
                        icon: Icons.lock_outline,
                        title: 'Security',
                        meta: store.strictModeEnabled ? 'Strict Mode ON' : 'Standard Lock',
                        onTap: () => Navigator.of(context).pushNamed(AppRoutes.security),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DgSectionHeader(
                  title: 'Upcoming Schedules',
                  trailingLabel: 'Manage',
                  onTrailingTap: () => Navigator.of(context).pushNamed(AppRoutes.schedules),
                ),
                const SizedBox(height: 8),
                if (store.schedules.isEmpty)
                  const DgEmptyState(
                    icon: Icons.schedule,
                    title: 'No schedules configured',
                    subtitle: 'All active rules apply permanently until a schedule is created.',
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < store.schedules.length; i++) ...[
                          if (i > 0) const Divider(),
                          _SchedulePreviewRow(schedule: store.schedules[i]),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                DgSectionHeader(
                  title: 'Recent Activity',
                  trailingLabel: 'Full Log',
                  onTrailingTap: () => Navigator.of(context).pushNamed(AppRoutes.activity),
                ),
                const SizedBox(height: 8),
                if (store.activityEvents.isEmpty)
                  const DgEmptyState(
                    icon: Icons.history,
                    title: 'No recent events',
                    subtitle: 'Events evaluated by the policy engine will appear here.',
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0;
                            i < store.activityEvents.take(4).length;
                            i++) ...[
                          if (i > 0) const Divider(),
                          _ActivityPreviewRow(event: store.activityEvents[i]),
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

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.onSettingsTap});

  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: Row(
        children: [
          const DgLogoMark(size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('DomainGuard', style: AppTypography.headline),
                Text(
                  'Personal Access Control',
                  style: AppTypography.bodySecondary.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: onSettingsTap,
            borderRadius: BorderRadius.circular(2),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.card,
                border: Border.all(color: AppColors.border, width: 1),
                borderRadius: BorderRadius.circular(2),
              ),
              child: const Icon(Icons.tune, size: 18, color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProtectionConsoleCard extends StatelessWidget {
  const _ProtectionConsoleCard({
    required this.state,
    required this.switchValue,
    required this.protectionError,
    required this.onToggle,
  });

  final ProtectionState state;
  final bool switchValue;
  final String? protectionError;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final (String headline, String detail, DgStatusTone tone, String badge) =
        switch (state) {
      ProtectionState.protected => (
          'Protected',
          'Local DNS filtering is active. Configured domain rules are being enforced.',
          DgStatusTone.allowed,
          'ACTIVE',
        ),
      ProtectionState.disabled => (
          'Protection Disabled',
          'Turn on protection to filter website DNS queries on this device.',
          DgStatusTone.neutral,
          'OFF',
        ),
      ProtectionState.permissionRequired => (
          'Permission Required',
          'Android VPN permission is required before website filtering can start.',
          DgStatusTone.warning,
          'PERMISSION',
        ),
      ProtectionState.starting => (
          'Starting Protection…',
          'Establishing local VPN interface and loading policy rules.',
          DgStatusTone.neutral,
          'STARTING',
        ),
      ProtectionState.stopped => (
          'Protection Stopped',
          'The VPN service stopped. Re-enable protection to resume DNS filtering.',
          DgStatusTone.warning,
          'STOPPED',
        ),
      ProtectionState.error => (
          'Protection Error',
          protectionError ?? 'Unable to establish local VPN filtering.',
          DgStatusTone.blocked,
          'ERROR',
        ),
    };

    return DgCard(
      borderColor: AppColors.strongBorder,
      borderWidth: 1.2,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DgStatusBadge(label: badge, tone: tone),
              const Spacer(),
              Text(
                'DNS FILTERING',
                style: AppTypography.label.copyWith(fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(headline, style: AppTypography.displayMedium),
                    const SizedBox(height: 6),
                    Text(detail, style: AppTypography.bodySecondary),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              DgSwitch(value: switchValue, onChanged: onToggle),
            ],
          ),
          if (state == ProtectionState.permissionRequired) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            DgSecondaryButton(
              label: 'Review & Grant Permissions',
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.permissions),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModuleStatusRow extends StatelessWidget {
  const _ModuleStatusRow({
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.tone,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String badgeLabel;
  final DgStatusTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.title),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTypography.bodySecondary.copyWith(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            DgStatusBadge(label: badgeLabel, tone: tone),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.secondaryInk),
          ],
        ),
      ),
    );
  }
}

class _QuickNavCard extends StatelessWidget {
  const _QuickNavCard({
    required this.icon,
    required this.title,
    required this.meta,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.ink),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: AppTypography.bodySecondary.copyWith(fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SchedulePreviewRow extends StatelessWidget {
  const _SchedulePreviewRow({required this.schedule});

  final PolicySchedule schedule;

  @override
  Widget build(BuildContext context) {
    final firstWindow = schedule.windows.isNotEmpty ? schedule.windows.first : null;
    final windowText = firstWindow == null
        ? 'No windows'
        : '${firstWindow.startFormatted}–${firstWindow.endFormatted}'
            '${firstWindow.isOvernight ? ' (overnight)' : ''}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(schedule.name, style: AppTypography.title),
                const SizedBox(height: 2),
                Text(windowText, style: AppTypography.mono.copyWith(fontSize: 12)),
              ],
            ),
          ),
          DgStatusBadge(
            label: schedule.enabled ? 'Active' : 'Paused',
            tone: schedule.enabled ? DgStatusTone.inverse : DgStatusTone.neutral,
          ),
        ],
      ),
    );
  }
}

class _ActivityPreviewRow extends StatelessWidget {
  const _ActivityPreviewRow({required this.event});

  final ActivityEvent event;

  @override
  Widget build(BuildContext context) {
    final isBlock = event.decision == 'BLOCK';
    final hh = event.timestamp.hour.toString().padLeft(2, '0');
    final mm = event.timestamp.minute.toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Text('$hh:$mm', style: AppTypography.mono.copyWith(color: AppColors.secondaryInk)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.subject,
                  style: AppTypography.title.copyWith(fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${event.eventType.wireValue} · ${event.isRecorded ? 'Recorded' : 'Demo'}',
                  style: AppTypography.bodySecondary.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DgStatusBadge(
            label: event.decision,
            tone: isBlock ? DgStatusTone.blocked : DgStatusTone.allowed,
          ),
        ],
      ),
    );
  }
}
