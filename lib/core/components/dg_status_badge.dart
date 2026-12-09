import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';

enum DgStatusTone {
  neutral,
  inverse,
  blocked,
  allowed,
  warning,
}

/// Crisp rectangular status tag with restrained monochrome or muted status ink.
class DgStatusBadge extends StatelessWidget {
  const DgStatusBadge({
    super.key,
    required this.label,
    this.tone = DgStatusTone.neutral,
    this.icon,
  });

  final String label;
  final DgStatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color border) = switch (tone) {
      DgStatusTone.neutral => (AppColors.mutedSurface, AppColors.ink, AppColors.border),
      DgStatusTone.inverse => (AppColors.ink, AppColors.inverseText, AppColors.ink),
      DgStatusTone.blocked => (AppColors.blockedBg, AppColors.blocked, AppColors.blockedBorder),
      DgStatusTone.allowed => (AppColors.allowedBg, AppColors.allowed, AppColors.allowedBorder),
      DgStatusTone.warning => (AppColors.warningBg, AppColors.warning, AppColors.warningBorder),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border, width: 1),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label.toUpperCase(),
            style: AppTypography.label.copyWith(
              color: fg,
              fontSize: 10,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}
