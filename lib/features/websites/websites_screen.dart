import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/models/policy_models.dart';
import '../../core/services/policy_store.dart';
import '../../core/services/policy_store_scope.dart';

enum _DomainFilter { all, blocked, allowed }

class WebsitesScreen extends StatefulWidget {
  const WebsitesScreen({super.key});

  @override
  State<WebsitesScreen> createState() => _WebsitesScreenState();
}

class _WebsitesScreenState extends State<WebsitesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _DomainFilter _filter = _DomainFilter.all;
  String? _categoryFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);
    final rules = store.domainRules.where((rule) {
      if (_filter == _DomainFilter.blocked && rule.action != RuleAction.block) {
        return false;
      }
      if (_filter == _DomainFilter.allowed && rule.action != RuleAction.allow) {
        return false;
      }
      if (_categoryFilter != null && rule.categoryId != _categoryFilter) {
        return false;
      }
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        return rule.domain.toLowerCase().contains(q) ||
            rule.notes.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return SafeArea(
      child: Column(
        children: [
          DgScreenHeader(
            title: 'Websites',
            subtitle: '${store.domainRules.length} domain & subdomain rules',
            actions: [
              DgPrimaryButton(
                label: 'Add Domain',
                icon: Icons.add,
                expanded: false,
                onPressed: () => _openRuleSheet(context, store),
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
                    title: 'Website Restrictions',
                    subtitle: store.websiteRestrictionsEnabled
                        ? 'Enabled domain rules are active when DNS filtering is on.'
                        : 'Off by default. Enable to enforce configured domain rules.',
                    value: store.websiteRestrictionsEnabled,
                    onChanged: store.setWebsiteRestrictionsEnabled,
                  ),
                ),
                const SizedBox(height: 12),
                DgSearchField(
                  controller: _searchController,
                  hint: 'Search domains (e.g. youtube.com, reddit.com)…',
                  onChanged: (val) => setState(() => _query = val.trim()),
                ),
                const SizedBox(height: 12),
                DgSegmentedControl<_DomainFilter>(
                  options: const [
                    (_DomainFilter.all, 'ALL'),
                    (_DomainFilter.blocked, 'BLOCKED'),
                    (_DomainFilter.allowed, 'ALLOWED'),
                  ],
                  selected: _filter,
                  onChanged: (v) => setState(() => _filter = v),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _CategoryChip(
                        label: 'All Categories',
                        selected: _categoryFilter == null,
                        onTap: () => setState(() => _categoryFilter = null),
                      ),
                      for (final cat in store.categories) ...[
                        const SizedBox(width: 6),
                        _CategoryChip(
                          label: cat.name,
                          selected: _categoryFilter == cat.id,
                          onTap: () => setState(() => _categoryFilter = cat.id),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (rules.isEmpty)
                  DgEmptyState(
                    icon: Icons.language,
                    title: 'No matching domain rules',
                    subtitle: _query.isNotEmpty
                        ? 'No rules matched "$_query". Try clearing your search filter.'
                        : 'Add a domain rule such as youtube.com or reddit.com to begin.',
                    actionLabel: 'Add Domain Rule',
                    onAction: () => _openRuleSheet(context, store),
                  )
                else
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        const DgTableHeader(leading: 'Domain', trailing: 'Policy'),
                        for (var i = 0; i < rules.length; i++) ...[
                          if (i > 0) const Divider(),
                          _DomainRuleRow(
                            rule: rules[i],
                            categoryName: store.categoryName(rules[i].categoryId),
                            scheduleLabel: store.scheduleName(rules[i].scheduleId),
                            onToggle: (val) => store.updateDomainRule(
                              rules[i].copyWith(enabled: val),
                            ),
                            onEdit: () => _openRuleSheet(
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
                  label: 'Test Domain Against Python Engine',
                  icon: Icons.play_arrow_outlined,
                  onPressed: () => _openTestDomainDialog(context, store),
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
    DomainRule rule,
  ) async {
    final confirmed = await showDgConfirmDialog(
      context,
      title: 'Delete Domain Rule',
      message: 'Remove "${rule.domain}" from your policy snapshot?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed) {
      await store.deleteDomainRule(rule.id);
    }
  }

  Future<void> _openRuleSheet(
    BuildContext context,
    PolicyStore store, {
    DomainRule? existing,
  }) async {
    final domainCtrl = TextEditingController(text: existing?.domain ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var action = existing?.action ?? RuleAction.block;
    var timing = existing?.timing ?? RuleTiming.always;
    var categoryId = existing?.categoryId ??
        (store.categories.isNotEmpty ? store.categories.first.id : 'custom');
    var scheduleId = existing?.scheduleId ??
        (store.schedules.isNotEmpty ? store.schedules.first.id : null);
    String? domainError;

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
                          existing == null ? 'Add Domain Rule' : 'Edit Domain Rule',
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
                    controller: domainCtrl,
                    label: 'Domain or Subdomain',
                    hint: 'e.g. youtube.com or m.reddit.com',
                    errorText: domainError,
                    keyboardType: TextInputType.url,
                    onChanged: (_) {
                      if (domainError != null) {
                        setSheetState(() => domainError = null);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('RESTRICTION TYPE', style: AppTypography.label),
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
                  const Text('RULE DURATION', style: AppTypography.label),
                  const SizedBox(height: 6),
                  DgSegmentedControl<RuleTiming>(
                    options: const [
                      (RuleTiming.always, 'PERMANENT'),
                      (RuleTiming.scheduled, 'SCHEDULED'),
                    ],
                    selected: timing,
                    onChanged: (v) => setSheetState(() => timing = v),
                  ),
                  if (timing == RuleTiming.scheduled) ...[
                    const SizedBox(height: 12),
                    const Text('SCHEDULE', style: AppTypography.label),
                    const SizedBox(height: 6),
                    if (store.schedules.isEmpty)
                      const DgNoticeBanner(
                        title: 'No Schedules Available',
                        message: 'Create a schedule first, or switch duration to Permanent.',
                        tone: DgNoticeTone.warning,
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: scheduleId ?? store.schedules.first.id,
                        items: [
                          for (final s in store.schedules)
                            DropdownMenuItem(value: s.id, child: Text(s.name)),
                        ],
                        onChanged: (val) => setSheetState(() => scheduleId = val),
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
                    onChanged: (val) {
                      if (val != null) setSheetState(() => categoryId = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  DgTextField(
                    controller: notesCtrl,
                    label: 'Notes / Description',
                    hint: 'Optional reason for this rule',
                    maxLines: 2,
                  ),
                  const SizedBox(height: 18),
                  DgPrimaryButton(
                    label: existing == null ? 'Save Domain Rule' : 'Update Rule',
                    onPressed: () async {
                      final raw = domainCtrl.text.trim().toLowerCase();
                      final cleaned = raw
                          .replaceFirst(RegExp(r'^https?://'), '')
                          .split('/')
                          .first;
                      if (cleaned.isEmpty ||
                          !RegExp(r'^[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(cleaned)) {
                        setSheetState(() {
                          domainError = 'Enter a valid hostname (e.g. youtube.com)';
                        });
                        return;
                      }
                      if (timing == RuleTiming.scheduled &&
                          (scheduleId == null || store.schedules.isEmpty)) {
                        setSheetState(() {
                          domainError = 'Select a schedule or choose Permanent.';
                        });
                        return;
                      }

                      final rule = DomainRule(
                        id: existing?.id ??
                            'dom_${DateTime.now().microsecondsSinceEpoch}',
                        domain: cleaned,
                        action: action,
                        timing: timing,
                        scheduleId:
                            timing == RuleTiming.scheduled ? scheduleId : null,
                        categoryId: categoryId,
                        enabled: existing?.enabled ?? true,
                        notes: notesCtrl.text.trim(),
                      );
                      if (existing == null) {
                        await store.addDomainRule(rule);
                      } else {
                        await store.updateDomainRule(rule);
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

  Future<void> _openTestDomainDialog(
    BuildContext context,
    PolicyStore store,
  ) async {
    final ctrl = TextEditingController(text: 'www.youtube.com');
    String? resultText;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Evaluate Domain Event'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DgTextField(
                controller: ctrl,
                label: 'Hostname / Subdomain',
                hint: 'e.g. www.youtube.com',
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
                      final subject = ctrl.text.trim();
                      if (subject.isEmpty) return;
                      final res = await store.evaluateLiveEvent(
                        eventType: PolicyEventType.dnsQuery,
                        subject: subject,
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

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.card,
          border: Border.all(
            color: selected ? AppColors.ink : AppColors.border,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Text(
          label,
          style: AppTypography.label.copyWith(
            fontSize: 11,
            color: selected ? AppColors.inverseText : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

class _DomainRuleRow extends StatelessWidget {
  const _DomainRuleRow({
    required this.rule,
    required this.categoryName,
    required this.scheduleLabel,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final DomainRule rule;
  final String categoryName;
  final String scheduleLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isBlock = rule.action == RuleAction.block;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rule.domain,
                  style: AppTypography.title.copyWith(
                    decoration: rule.enabled ? null : TextDecoration.lineThrough,
                    color: rule.enabled ? AppColors.ink : AppColors.secondaryInk,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DgStatusBadge(
                label: isBlock ? 'Blocked' : 'Allowed',
                tone: isBlock ? DgStatusTone.blocked : DgStatusTone.allowed,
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
                  child: Text(
                    'EDIT',
                    style: AppTypography.label.copyWith(color: AppColors.ink),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onDelete,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'DELETE',
                    style: AppTypography.label.copyWith(color: AppColors.blocked),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
