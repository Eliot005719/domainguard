import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../core/services/policy_store.dart';
import '../../core/services/policy_store_scope.dart';

class SecurityScreen extends StatelessWidget {
  const SecurityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PolicyStoreScope.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const DgScreenHeader(
              title: 'Security',
              subtitle: 'Access lock, strict mode & native permissions',
              showBack: true,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const DgNoticeBanner(
                    title: 'Native Security Boundaries',
                    message:
                        'PIN configuration here protects in-app console actions in memory. Hardware-backed keystore persistence, Android BiometricPrompt, and Device Admin uninstall protection require native Kotlin implementation.',
                    tone: DgNoticeTone.warning,
                  ),
                  const SizedBox(height: 16),
                  const DgSectionHeader(title: 'Console Lock'),
                  const SizedBox(height: 8),
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Console PIN', style: AppTypography.title),
                                    const SizedBox(height: 2),
                                    Text(
                                      store.pinConfigured
                                          ? '4–8 digit PIN is configured for this session.'
                                          : 'No PIN configured.',
                                      style: AppTypography.bodySecondary,
                                    ),
                                  ],
                                ),
                              ),
                              DgStatusBadge(
                                label: store.pinConfigured ? 'Set' : 'Unset',
                                tone: store.pinConfigured
                                    ? DgStatusTone.allowed
                                    : DgStatusTone.neutral,
                              ),
                            ],
                          ),
                        ),
                        const Divider(),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: DgPrimaryButton(
                                  label: store.pinConfigured
                                      ? 'Change PIN'
                                      : 'Configure PIN',
                                  onPressed: () => _openPinDialog(context, store),
                                ),
                              ),
                              if (store.pinConfigured) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: DgDangerButton(
                                    label: 'Remove PIN',
                                    onPressed: () async {
                                      final ok = await showDgConfirmDialog(
                                        context,
                                        title: 'Remove Console PIN',
                                        message:
                                            'Disable PIN protection for rule edits?',
                                        confirmLabel: 'Remove',
                                        destructive: true,
                                      );
                                      if (ok) store.removePin();
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const Divider(),
                        DgToggleRow(
                          title: 'Biometric Unlock',
                          subtitle: store.pinConfigured
                              ? 'Requires native Android BiometricPrompt bridge.'
                              : 'Configure a PIN before enabling biometric preference.',
                          value: store.biometricEnabled,
                          onChanged: store.pinConfigured
                              ? store.setBiometricEnabled
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const DgSectionHeader(title: 'Protection Discipline'),
                  const SizedBox(height: 8),
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        DgToggleRow(
                          title: 'Strict Mode',
                          subtitle:
                              'Require confirmation before disabling protection or deleting active rules.',
                          value: store.strictModeEnabled,
                          onChanged: store.setStrictModeEnabled,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const DgSectionHeader(title: 'Security Permission Status'),
                  const SizedBox(height: 8),
                  DgCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        const DgTableHeader(leading: 'Permission', trailing: 'State'),
                        _PermRow(
                          title: 'VPN Service',
                          subtitle: 'Local DNS filtering interface',
                          granted: store.vpnPermissionGranted,
                          notGrantedLabel: 'Not Granted',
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
      ),
    );
  }

  Future<void> _openPinDialog(BuildContext context, PolicyStore store) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(store.pinConfigured ? 'Change PIN' : 'Configure PIN'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (store.pinConfigured) ...[
                  DgTextField(
                    controller: currentCtrl,
                    label: 'Current PIN',
                    obscureText: true,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),
                ],
                DgTextField(
                  controller: newCtrl,
                  label: 'New PIN (4–8 digits)',
                  obscureText: true,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                DgTextField(
                  controller: confirmCtrl,
                  label: 'Confirm PIN',
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  errorText: error,
                ),
              ],
            ),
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
                    label: 'Save PIN',
                    onPressed: () {
                      if (store.pinConfigured &&
                          !store.verifyPin(currentCtrl.text.trim())) {
                        setDlgState(() => error = 'Current PIN is incorrect.');
                        return;
                      }
                      final p1 = newCtrl.text.trim();
                      final p2 = confirmCtrl.text.trim();
                      if (!RegExp(r'^\d{4,8}$').hasMatch(p1)) {
                        setDlgState(() => error = 'Enter 4 to 8 numeric digits.');
                        return;
                      }
                      if (p1 != p2) {
                        setDlgState(() => error = 'PINs do not match.');
                        return;
                      }
                      store.configurePin(p1);
                      Navigator.of(ctx).pop();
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

class _PermRow extends StatelessWidget {
  const _PermRow({
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.notGrantedLabel,
  });

  final String title;
  final String subtitle;
  final bool granted;
  final String notGrantedLabel;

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
                Text(title, style: AppTypography.title),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.bodySecondary.copyWith(
                    fontSize: 12,
                    color: AppColors.secondaryInk,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DgStatusBadge(
            label: granted ? 'Granted' : notGrantedLabel,
            tone: granted ? DgStatusTone.allowed : DgStatusTone.warning,
          ),
        ],
      ),
    );
  }
}
