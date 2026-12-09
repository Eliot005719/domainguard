import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/models/policy_models.dart';
import '../../core/services/policy_store.dart';
import '../../core/services/policy_store_scope.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DgScreenHeader(
              title: 'Categories',
              subtitle: 'Extensible policy groupings',
              showBack: true,
              actions: [
                DgPrimaryButton(
                  label: 'New',
                  icon: Icons.add,
                  expanded: false,
                  onPressed: () => _openAddCategoryDialog(context, store),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const DgNoticeBanner(
                    title: 'Category Enforcement',
                    message:
                        'Disabling a category pauses all domain and IntentGuard rules assigned to it in the Python policy snapshot.',
                  ),
                  const SizedBox(height: 14),
                  for (final cat in store.categories) ...[
                    _CategoryCard(
                      category: cat,
                      domains: store.domainRules
                          .where((r) => r.categoryId == cat.id)
                          .toList(),
                      keywords: store.keywordRules
                          .where((k) => k.categoryId == cat.id)
                          .toList(),
                      onToggle: (v) => store.toggleCategory(cat.id, v),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddCategoryDialog(
    BuildContext context,
    PolicyStore store,
  ) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('New Custom Category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DgTextField(
                controller: nameCtrl,
                label: 'Category Name',
                hint: 'e.g. News & Forums',
                errorText: error,
              ),
              const SizedBox(height: 12),
              DgTextField(
                controller: descCtrl,
                label: 'Description',
                hint: 'Optional policy summary',
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: DgSecondaryButton(
                    label: 'Cancel',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DgPrimaryButton(
                    label: 'Create',
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) {
                        setDlgState(() => error = 'Enter a category name.');
                        return;
                      }
                      await store.addCategory(
                        PolicyCategory(
                          id: 'cat_${DateTime.now().microsecondsSinceEpoch}',
                          name: name,
                          description: descCtrl.text.trim().isEmpty
                              ? 'Custom user-defined policy category.'
                              : descCtrl.text.trim(),
                          isCustom: true,
                        ),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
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

class _CategoryCard extends StatefulWidget {
  const _CategoryCard({
    required this.category,
    required this.domains,
    required this.keywords,
    required this.onToggle,
  });

  final PolicyCategory category;
  final List<DomainRule> domains;
  final List<KeywordRule> keywords;
  final ValueChanged<bool> onToggle;

  @override
  State<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<_CategoryCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final total = widget.domains.length + widget.keywords.length;

    return DgCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(widget.category.name, style: AppTypography.title),
                          ),
                          if (widget.category.isCustom) ...[
                            const SizedBox(width: 8),
                            const DgStatusBadge(label: 'Custom'),
                          ],
                        ],
                      ),
                    ),
                    DgSwitch(
                      value: widget.category.enabled,
                      onChanged: widget.onToggle,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(widget.category.description, style: AppTypography.bodySecondary),
                const SizedBox(height: 10),
                Row(
                  children: [
                    DgStatusBadge(
                      label: '${widget.domains.length} domains · ${widget.keywords.length} keywords',
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Text(
                        _expanded ? 'HIDE RULES' : 'INSPECT ($total)',
                        style: AppTypography.label.copyWith(
                          color: AppColors.ink,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(14),
              child: total == 0
                  ? Text(
                      'No rules currently assigned to this category.',
                      style: AppTypography.bodySecondary.copyWith(fontSize: 12),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final d in widget.domains)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                const DgStatusBadge(label: 'DOMAIN'),
                                const SizedBox(width: 8),
                                Expanded(child: Text(d.domain, style: AppTypography.mono)),
                              ],
                            ),
                          ),
                        for (final k in widget.keywords)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                const DgStatusBadge(label: 'INTENT'),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text('"${k.keyword}"', style: AppTypography.mono),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
