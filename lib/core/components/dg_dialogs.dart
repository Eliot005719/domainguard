import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import 'dg_buttons.dart';

Future<bool> showDgConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(
          children: [
            Expanded(
              child: DgSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: destructive
                  ? DgDangerButton(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    )
                  : DgPrimaryButton(
                      label: confirmLabel,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}

enum DgNoticeTone { info, warning, error }

/// Restrained e-ink notice banner for capability, permission, or mock-data disclosures.
class DgNoticeBanner extends StatelessWidget {
  const DgNoticeBanner({
    super.key,
    required this.title,
    required this.message,
    this.tone = DgNoticeTone.info,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final DgNoticeTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color border, IconData icon) = switch (tone) {
      DgNoticeTone.info => (
          AppColors.mutedSurface,
          AppColors.ink,
          AppColors.border,
          Icons.info_outline,
        ),
      DgNoticeTone.warning => (
          AppColors.warningBg,
          AppColors.warning,
          AppColors.warningBorder,
          Icons.warning_amber_outlined,
        ),
      DgNoticeTone.error => (
          AppColors.blockedBg,
          AppColors.blocked,
          AppColors.blockedBorder,
          Icons.error_outline,
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border, width: 1),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.title.copyWith(fontSize: 13, color: fg),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: AppTypography.bodySecondary.copyWith(fontSize: 12, color: fg),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: onAction,
                    child: Text(
                      actionLabel!,
                      style: AppTypography.label.copyWith(
                        color: fg,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
