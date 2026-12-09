import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const DgScreenHeader(
              title: 'DomainGuard Overview',
              subtitle: 'Local-first digital access console',
              showBack: true,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: Column(
                      children: [
                        const DgLogoMark(size: 88),
                        const SizedBox(height: 16),
                        const Text('DomainGuard', style: AppTypography.displayLarge),
                        const SizedBox(height: 6),
                        Text(
                          'Precision Access Control · Local-First Policy Engine',
                          style: AppTypography.label.copyWith(color: AppColors.secondaryInk),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const DgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('1. Embedded Python Policy Engine', style: AppTypography.title),
                        SizedBox(height: 4),
                        Text(
                          'Website, keyword, and recurring schedule policies are evaluated locally through the embedded Python engine. Timed application blocking is handled by a separate native Android service.',
                          style: AppTypography.bodySecondary,
                        ),
                        SizedBox(height: 14),
                        Text('2. IntentGuard & Supported Interfaces', style: AppTypography.title),
                        SizedBox(height: 4),
                        Text(
                          'Search intent matching operates on supported interfaces and permissions without claiming universal HTTPS payload inspection.',
                          style: AppTypography.bodySecondary,
                        ),
                        SizedBox(height: 14),
                        Text('3. Honest Enforcement Status', style: AppTypography.title),
                        SizedBox(height: 4),
                        Text(
                          'DomainGuard never reports protection as active unless the native Android enforcement service and permissions are running.',
                          style: AppTypography.bodySecondary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  DgPrimaryButton(
                    label: 'Return to Console',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
