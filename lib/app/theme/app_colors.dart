import 'package:flutter/material.dart';

/// Monochrome e-ink inspired palette for DomainGuard.
abstract final class AppColors {
  // Core surfaces & ink
  static const Color paper = Color(0xFFF4F2ED);
  static const Color card = Color(0xFFFAF9F6);
  static const Color mutedSurface = Color(0xFFEAE8E1);
  static const Color ink = Color(0xFF171717);
  static const Color secondaryInk = Color(0xFF656565);
  static const Color tertiaryInk = Color(0xFF8A8880);
  static const Color inverseText = Color(0xFFFAF9F6);

  // Structural borders
  static const Color border = Color(0xFFC9C7C0);
  static const Color subtleBorder = Color(0xFFDDDAD2);
  static const Color strongBorder = Color(0xFF171717);

  // Restrained status palette (used sparingly for policy & service states)
  static const Color blocked = Color(0xFF8B2626);
  static const Color blockedBg = Color(0xFFF3E8E8);
  static const Color blockedBorder = Color(0xFFC8A4A4);

  static const Color allowed = Color(0xFF245C3E);
  static const Color allowedBg = Color(0xFFE6EFEA);
  static const Color allowedBorder = Color(0xFFA4C2B0);

  static const Color warning = Color(0xFF8A5A12);
  static const Color warningBg = Color(0xFFF4EDE0);
  static const Color warningBorder = Color(0xFFD0BA93);
}
