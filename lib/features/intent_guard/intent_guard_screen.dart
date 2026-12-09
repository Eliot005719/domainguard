import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/models/policy_models.dart';
import '../../core/services/policy_store.dart';
import '../../core/services/policy_store_scope.dart';

class IntentGuardScreen extends StatefulWidget {
  const IntentGuardScreen({super.key});

  @override
  State<IntentGuardScreen> createState() => _IntentGuardScreenState();
}

class _IntentGuardScreenState extends State<IntentGuardScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);
    final rules = store.keywordRules.where((r) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return r.keyword.toLowerCase().contains(q) ||
          r.notes.toLowerCase().contains(q);
    }).toList();

    return SafeArea(
      child: Column(
        children: [
          DgScreenHeader(
            title: 'IntentGuard',
            subtitle: 'Search intent & keyword policy console',
            actions: [
              DgPrimaryButton(
                label: 'New Rule',
                icon: Icons.add,
                expanded: false,
                onPressed: () => _openKeywordSheet(context, store),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DgCard(
                  borderColor: AppColors.strongBorder,
                  padding: EdgeInsets.zero,
                  child: DgToggleRow(
                    title: 'IntentGuard Policy Evaluation',
                    subtitle: store.intentGuardEnabled
                        ? 'Keyword rules are active in the Python policy snapshot.'
                        : 'Keyword rules are paused in the policy snapshot.',
                    value: store.intentGuardEnabled,
                    onChanged: store.setIntentGuardEnabled,
                  ),
                ),
                const SizedBox(height: 12),
                const DgNoticeBanner(
                  title: 'Supported Detection Scope',
                  message:
                      'IntentGuard evaluates search intent exposed by supported browser/search interfaces and Accessibility permissions. Encrypted HTTPS payloads are not universally inspectable.',
                  tone: DgNoticeTone.info,
                ),
                const SizedBox(height: 16),
                const DgSectionHeader(title: 'Detection Interfaces & Permissions'),
                const SizedBox(height: 8),
                DgCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      const DgTableHeader(leading: 'Interface', trailing: 'Status'),
                      _CapabilityRow(
                        name: 'Python Keyword Matcher',
                        detail: 'Exact, Partial (Contains), and Word-boundary modes',
                        badge: store.engineStatus.snapshotLoaded ? 'Ready' : 'Idle',
                        tone: store.engineStatus.snapshotLoaded
                            ? DgStatusTone.allowed
                            : DgStatusTone.neutral,
                      ),
                      const Divider(),
                      _CapabilityRow(
                        name: 'Search-input observer',
                        detail:
                            'Not implemented. The separate app-blocking service does not read search text.',
                        badge: 'Unavailable',
                        tone: DgStatusTone.neutral,
                      ),
                      const Divider(),
                      const _CapabilityRow(
                        name: 'Plaintext DNS / URL Metadata',
                        detail: 'Subject to OS VPN service & unencrypted query headers',
                        badge: 'Awaiting Native VPN',
                        tone: DgStatusTone.neutral,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                DgSearchField(
                  controller: _searchController,
                  hint: 'Filter configured keyword rules…',
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
                const SizedBox(height: 12),
                DgSectionHeader(
                  title: 'Configured Keyword Rules (${rules.length})',
                ),
                const SizedBox(height: 8),
                if (rules.isEmpty)
                  DgEmptyState(
                    icon: Icons.psychology_outlined,
                    title: 'No keyword rules found',
                    subtitle:
                        'Add a keyword rule to detect configured search intent in supported interfaces.',
                    actionLabel: 'Create Keyword Rule',
                    onAction: () => _openKeywordSheet(context, store),
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < rules.length; i++) ...[
                          if (i > 0) const Divider(),
                          _KeywordRuleRow(
                            rule: rules[i],
                            categoryName: store.categoryName(rules[i].categoryId),
                            scheduleLabel: store.scheduleName(rules[i].scheduleId),
                            onToggle: (v) => store.updateKeywordRule(
                              rules[i].copyWith(enabled: v),
                            ),
                            onEdit: () => _openKeywordSheet(
                              context,
                              store,
                              existing: rules[i],
                            ),
                            onDelete: () => _confirmDelete(context, store, rules[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                DgSecondaryButton(
                  label: 'Test Search Query Against IntentGuard',
                  icon: Icons.play_arrow_outlined,
                  onPressed: () => _openTestQueryDialog(context, store),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    PolicyStore store,
    KeywordRule rule,
  ) async {
    final ok = await showDgConfirmDialog(
      context,
      title: 'Delete Keyword Rule',
      message: 'Remove "${rule.keyword}" from IntentGuard?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok) await store.deleteKeywordRule(rule.id);
  }

  Future<void> _openKeywordSheet(
    BuildContext context,
    PolicyStore store, {
    KeywordRule? existing,
  }) async {
    final kwCtrl = TextEditingController(text: existing?.keyword ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var matchMode = existing?.matchMode ?? KeywordMatchMode.contains;
    var action = existing?.action ?? RuleAction.block;
    var timing = existing?.timing ?? RuleTiming.always;
    var categoryId = existing?.categoryId ??
        (store.categories.isNotEmpty ? store.categories.first.id : 'custom');
    var scheduleId = existing?.scheduleId ??
        (store.schedules.isNotEmpty ? store.schedules.first.id : null);
    String? kwError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          existing == null
                              ? 'Create Keyword Rule'
                              : 'Edit Keyword Rule',
                          style: AppTypography.headline,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close, color: AppColors.ink),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DgTextField(
                    controller: kwCtrl,
                    label: 'Keyword or Phrase',
                    hint: 'e.g. configured restricted term',
                    errorText: kwError,
                    onChanged: (_) {
                      if (kwError != null) setSheetState(() => kwError = null);
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('MATCHING MODE', style: AppTypography.label),
                  const SizedBox(height: 6),
                  DgSegmentedControl<KeywordMatchMode>(
                    options: const [
                      (KeywordMatchMode.exact, 'EXACT'),
                      (KeywordMatchMode.contains, 'PARTIAL'),
                      (KeywordMatchMode.word, 'WORD'),
                    ],
                    selected: matchMode,
                    onChanged: (v) => setSheetState(() => matchMode = v),
                  ),
                  const SizedBox(height: 14),
                  const Text('ACTION', style: AppTypography.label),
                  const SizedBox(height: 6),
                  DgSegmentedControl<RuleAction>(
                    options: const [
                      (RuleAction.block, 'BLOCK'),
                      (RuleAction.allow, 'ALLOW'),
                    ],
                    selected: action,
                    onChanged: (v) => setSheetState(() => action = v),
                  ),
                  const SizedBox(height: 14),
                  const Text('DURATION', style: AppTypography.label),
                  const SizedBox(height: 6),
                  DgSegmentedControl<RuleTiming>(
                    options: const [
                      (RuleTiming.always, 'PERMANENT'),
                      (RuleTiming.scheduled, 'SCHEDULED'),
                    ],
                    selected: timing,
                    onChanged: (v) => setSheetState(() => timing = v),
                  ),
                  if (timing == RuleTiming.scheduled &&
                      store.schedules.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('SCHEDULE', style: AppTypography.label),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: scheduleId ?? store.schedules.first.id,
                      items: [
                        for (final s in store.schedules)
                          DropdownMenuItem(value: s.id, child: Text(s.name)),
                      ],
                      onChanged: (v) => setSheetState(() => scheduleId = v),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text('CATEGORY', style: AppTypography.label),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: store.categories.any((c) => c.id == categoryId)
                        ? categoryId
                        : (store.categories.isNotEmpty ? store.categories.first.id : null),
                    items: [
                      for (final c in store.categories)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheetState(() => categoryId = v);
                    },
                  ),
                  const SizedBox(height: 14),
                  DgTextField(
                    controller: notesCtrl,
                    label: 'Policy Notes',
                    hint: 'Optional rationale',
                    maxLines: 2,
                  ),
                  const SizedBox(height: 18),
                  DgPrimaryButton(
                    label: existing == null ? 'Save Keyword Rule' : 'Update Rule',
                    onPressed: () async {
                      final kw = kwCtrl.text.trim();
                      if (kw.isEmpty) {
                        setSheetState(() => kwError = 'Enter a keyword or phrase.');
                        return;
                      }
                      final rule = KeywordRule(
                        id: existing?.id ??
                            'kw_${DateTime.now().microsecondsSinceEpoch}',
                        keyword: kw,
                        matchMode: matchMode,
                        action: action,
                        timing: timing,
                        scheduleId:
                            timing == RuleTiming.scheduled ? scheduleId : null,
                        categoryId: categoryId,
                        enabled: existing?.enabled ?? true,
                        notes: notesCtrl.text.trim(),
                      );
                      if (existing == null) {
                        await store.addKeywordRule(rule);
                      } else {
                        await store.updateKeywordRule(rule);
                      }
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openTestQueryDialog(
    BuildContext context,
    PolicyStore store,
  ) async {
    final ctrl = TextEditingController(text: 'youtube shorts feed');
    String? resultText;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Evaluate Search Intent'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DgTextField(
                controller: ctrl,
                label: 'Simulated Search Input',
                hint: 'Enter query text…',
              ),
              if (resultText != null) ...[
                const SizedBox(height: 12),
                DgNoticeBanner(
                  title: 'Python Engine Decision',
                  message: resultText!,
                ),
              ],
              if (errorText != null) ...[
                const SizedBox(height: 12),
                DgNoticeBanner(
                  title: 'Evaluation Error',
                  message: errorText!,
                  tone: DgNoticeTone.error,
                ),
              ],
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: DgSecondaryButton(
                    label: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DgPrimaryButton(
                    label: 'Evaluate',
                    onPressed: () async {
                      final q = ctrl.text.trim();
                      if (q.isEmpty) return;
                      final res = await store.evaluateLiveEvent(
                        eventType: PolicyEventType.searchKeyword,
                        subject: q,
                        sourceApp: 'com.example.domainguard',
                      );
                      setDlgState(() {
                        if (res.event != null) {
                          resultText =
                              '${res.event!.decision} — ${res.event!.reason}';
                          errorText = null;
                        } else {
                          errorText = res.error;
                          resultText = null;
                        }
                      });
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow({
    required this.name,
    required this.detail,
    required this.badge,
    required this.tone,
  });

  final String name;
  final String detail;
  final String badge;
  final DgStatusTone tone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppTypography.title),
                const SizedBox(height: 2),
                Text(detail, style: AppTypography.bodySecondary.copyWith(fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DgStatusBadge(label: badge, tone: tone),
        ],
      ),
    );
  }
}

class _KeywordRuleRow extends StatelessWidget {
  const _KeywordRuleRow({
    required this.rule,
    required this.categoryName,
    required this.scheduleLabel,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final KeywordRule rule;
  final String categoryName;
  final String scheduleLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final modeLabel = switch (rule.matchMode) {
      KeywordMatchMode.exact => 'Exact',
      KeywordMatchMode.contains => 'Partial',
      KeywordMatchMode.word => 'Word',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '"${rule.keyword}"',
                  style: AppTypography.title.copyWith(
                    color: rule.enabled ? AppColors.ink : AppColors.secondaryInk,
                  ),
                ),
              ),
              DgStatusBadge(
                label: rule.action == RuleAction.block ? 'Block' : 'Allow',
                tone: rule.action == RuleAction.block
                    ? DgStatusTone.blocked
                    : DgStatusTone.allowed,
              ),
              const SizedBox(width: 10),
              DgSwitch(value: rule.enabled, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              DgStatusBadge(label: 'Mode: $modeLabel'),
              DgStatusBadge(
                label: rule.timing == RuleTiming.always
                    ? 'Permanent'
                    : 'Scheduled: $scheduleLabel',
              ),
              DgStatusBadge(label: categoryName),
            ],
          ),
          if (rule.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(rule.notes, style: AppTypography.bodySecondary.copyWith(fontSize: 12)),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text('EDIT', style: AppTypography.label.copyWith(color: AppColors.ink)),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onDelete,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text('DELETE', style: AppTypography.label.copyWith(color: AppColors.blocked)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
