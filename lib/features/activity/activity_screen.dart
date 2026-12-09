import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/models/policy_models.dart';
import '../../core/services/policy_store_scope.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);
    final events = store.activityEvents;

    final websiteBlocks = events
        .where(
          (e) =>
              e.decision == 'BLOCK' &&
              (e.eventType == PolicyEventType.dnsQuery ||
                  e.eventType == PolicyEventType.destination),
        )
        .length;
    final intentBlocks = events
        .where(
          (e) =>
              e.decision == 'BLOCK' &&
              e.eventType == PolicyEventType.searchKeyword,
        )
        .length;
    final appBlocks = events
        .where(
          (e) =>
              e.decision == 'BLOCK' &&
              (e.eventType == PolicyEventType.appNetwork ||
                  e.eventType == PolicyEventType.appLaunch),
        )
        .length;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DgScreenHeader(
              title: 'Activity & Statistics',
              subtitle: 'Local policy evaluation ledger',
              showBack: true,
              actions: [
                if (events.isNotEmpty)
                  DgSecondaryButton(
                    label: 'Clear',
                    expanded: false,
                    onPressed: () async {
                      final ok = await showDgConfirmDialog(
                        context,
                        title: 'Clear Activity Log',
                        message: 'Remove all recorded and demonstration events?',
                        confirmLabel: 'Clear Log',
                        destructive: true,
                      );
                      if (ok) store.clearAllActivity();
                    },
                  ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const DgNoticeBanner(
                    title: 'Privacy-First Logging',
                    message:
                        'DomainGuard does not store raw browsing history. Entries labeled DEMO are seeded examples; entries labeled RECORDED come directly from live Python engine evaluations.',
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DgStatTile(
                          label: 'Total Blocked',
                          value: '${store.totalBlockedEvents}',
                          sublabel: '${store.recordedEventCount} recorded',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DgStatTile(
                          label: 'Website Blocks',
                          value: '$websiteBlocks',
                          sublabel: 'DNS & destinations',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DgStatTile(
                          label: 'IntentGuard',
                          value: '$intentBlocks',
                          sublabel: 'Keyword matches',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DgStatTile(
                          label: 'App Events',
                          value: '$appBlocks',
                          sublabel: 'Network & launch',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const DgSectionHeader(title: 'Category Distribution'),
                  const SizedBox(height: 8),
                  DgCard(
                    child: Column(
                      children: [
                        _MiniBarRow(
                          label: 'Websites',
                          count: websiteBlocks,
                          total: store.totalBlockedEvents,
                        ),
                        const SizedBox(height: 10),
                        _MiniBarRow(
                          label: 'IntentGuard',
                          count: intentBlocks,
                          total: store.totalBlockedEvents,
                        ),
                        const SizedBox(height: 10),
                        _MiniBarRow(
                          label: 'Applications',
                          count: appBlocks,
                          total: store.totalBlockedEvents,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const DgSectionHeader(title: 'Event Ledger'),
                  const SizedBox(height: 8),
                  if (events.isEmpty)
                    const DgEmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Ledger is empty',
                      subtitle:
                          'Evaluate a domain or keyword in Websites or IntentGuard to record live decisions.',
                    )
                  else
                    DgCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          const DgTableHeader(leading: 'Event', trailing: 'Decision'),
                          for (var i = 0; i < events.length; i++) ...[
                            if (i > 0) const Divider(),
                            _LedgerRow(event: events[i]),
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
      ),
    );
  }
}

class _MiniBarRow extends StatelessWidget {
  const _MiniBarRow({
    required this.label,
    required this.count,
    required this.total,
  });

  final String label;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTypography.body),
            Text('$count', style: AppTypography.mono),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.mutedSurface,
            border: Border.all(color: AppColors.border, width: 1),
            borderRadius: BorderRadius.circular(1),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: ratio,
            child: Container(color: AppColors.ink),
          ),
        ),
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.event});

  final ActivityEvent event;

  @override
  Widget build(BuildContext context) {
    final isBlock = event.decision == 'BLOCK';
    final hh = event.timestamp.hour.toString().padLeft(2, '0');
    final mm = event.timestamp.minute.toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('$hh:$mm', style: AppTypography.mono.copyWith(color: AppColors.secondaryInk)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  event.subject,
                  style: AppTypography.title.copyWith(fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              DgStatusBadge(
                label: event.decision,
                tone: isBlock ? DgStatusTone.blocked : DgStatusTone.allowed,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              DgStatusBadge(
                label: event.isRecorded ? 'Recorded' : 'Demo',
                tone: event.isRecorded
                    ? DgStatusTone.inverse
                    : DgStatusTone.neutral,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${event.eventType.wireValue} · ${event.reason}',
                  style: AppTypography.bodySecondary.copyWith(fontSize: 11),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
