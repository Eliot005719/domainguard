import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../core/components/components.dart';
import '../../policy_engine_client.dart';

/// Developer / diagnostic route preserving the Phase 1 Python engine harness.
class EngineConsoleScreen extends StatefulWidget {
  const EngineConsoleScreen({super.key});

  @override
  State<EngineConsoleScreen> createState() => _EngineConsoleScreenState();
}

class _EngineConsoleScreenState extends State<EngineConsoleScreen> {
  final PolicyEngineClient _engine = PolicyEngineClient();
  String _message = 'Engine not initialized.';
  bool _busy = false;

  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (mounted) setState(() => _message = message);
    } on PolicyEngineException catch (error) {
      if (mounted) setState(() => _message = '${error.code}: ${error.message}');
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _initialize() async =>
      'Initialized: ${await _engine.initializeEngine()}';

  Future<String> _loadTestPolicy() async =>
      'Test policy loaded: ${await _engine.loadPolicySnapshot(const {
            "schedules": [],
            "rules": [
              {
                "id": "block_youtube",
                "rule_type": "DOMAIN",
                "target": "youtube.com",
                "action": "BLOCK",
              }
            ],
          })}';

  Future<String> _evaluate(String subject) async {
    final decision = await _engine.evaluateEvent({
      "event_type": "DNS_QUERY",
      "subject": subject,
      "source_app": "com.example.domainguard",
      "occurred_at": DateTime.now().toUtc().toIso8601String(),
    });
    return '$subject → ${decision['decision']} (${decision['reason']})';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const DgScreenHeader(
              title: 'Python Engine Console',
              subtitle: 'Developer MethodChannel diagnostic harness',
              showBack: true,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const DgNoticeBanner(
                    title: 'Direct Chaquopy Bridge',
                    message:
                        'Calls com.example.domainguard/policy_engine directly via PolicyEngineClient.',
                  ),
                  const SizedBox(height: 16),
                  DgPrimaryButton(
                    label: 'Initialize Python Engine',
                    onPressed: _busy ? null : () => _run(_initialize),
                  ),
                  const SizedBox(height: 10),
                  DgPrimaryButton(
                    label: 'Load Test Policy',
                    onPressed: _busy ? null : () => _run(_loadTestPolicy),
                  ),
                  const SizedBox(height: 10),
                  DgSecondaryButton(
                    label: 'Test YouTube Domain',
                    onPressed:
                        _busy ? null : () => _run(() => _evaluate('www.youtube.com')),
                  ),
                  const SizedBox(height: 10),
                  DgSecondaryButton(
                    label: 'Test Allowed Domain',
                    onPressed:
                        _busy ? null : () => _run(() => _evaluate('wikipedia.org')),
                  ),
                  const SizedBox(height: 20),
                  DgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('OUTPUT', style: AppTypography.label),
                        const SizedBox(height: 6),
                        Text(
                          _busy ? 'Working…' : _message,
                          style: AppTypography.mono,
                        ),
                      ],
                    ),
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
