import 'package:flutter/services.dart';

import '../../policy_engine_client.dart';
import '../models/policy_models.dart';

/// Coordinates DomainGuard policy snapshots and evaluations with the embedded
/// Python engine over the preserved [PolicyEngineClient] MethodChannel.
class PolicyEngineService {
  PolicyEngineService({PolicyEngineClient? client})
      : _client = client ?? PolicyEngineClient();

  final PolicyEngineClient _client;

  PolicyEngineClient get rawClient => _client;

  Future<EngineStatusSnapshot> initialize() async {
    try {
      final status = await _client.initializeEngine();
      return _parseStatus(status);
    } on PolicyEngineException catch (e) {
      return EngineStatusSnapshot(lastError: '${e.code}: ${e.message}');
    } on MissingPluginException {
      return const EngineStatusSnapshot(
        lastError: 'Native MethodChannel unavailable on this platform.',
      );
    } catch (e) {
      return EngineStatusSnapshot(lastError: e.toString());
    }
  }

  Future<EngineStatusSnapshot> fetchStatus() async {
    try {
      final status = await _client.getEngineStatus();
      return _parseStatus(status);
    } on PolicyEngineException catch (e) {
      return EngineStatusSnapshot(lastError: '${e.code}: ${e.message}');
    } on MissingPluginException {
      return const EngineStatusSnapshot(
        lastError: 'Native MethodChannel unavailable on this platform.',
      );
    } catch (e) {
      return EngineStatusSnapshot(lastError: e.toString());
    }
  }

  Future<EngineStatusSnapshot> syncSnapshot(Map<String, dynamic> snapshot) async {
    try {
      final status = await _client.loadPolicySnapshot(snapshot);
      return _parseStatus(status);
    } on PolicyEngineException catch (e) {
      return EngineStatusSnapshot(lastError: '${e.code}: ${e.message}');
    } on MissingPluginException {
      return const EngineStatusSnapshot(
        lastError: 'Native MethodChannel unavailable on this platform.',
      );
    } catch (e) {
      return EngineStatusSnapshot(lastError: e.toString());
    }
  }

  Future<({Map<String, dynamic>? decision, String? error})> evaluate({
    required PolicyEventType eventType,
    required String subject,
    String? sourceApp,
  }) async {
    try {
      final decision = await _client.evaluateEvent({
        'event_type': eventType.wireValue,
        'subject': subject,
        if (sourceApp != null && sourceApp.isNotEmpty) 'source_app': sourceApp,
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
      });
      return (decision: decision, error: null);
    } on PolicyEngineException catch (e) {
      return (decision: null, error: '${e.code}: ${e.message}');
    } on MissingPluginException {
      return (
        decision: null,
        error: 'Native MethodChannel unavailable on this platform.',
      );
    } catch (e) {
      return (decision: null, error: e.toString());
    }
  }

  EngineStatusSnapshot _parseStatus(Map<String, dynamic> map) {
    return EngineStatusSnapshot(
      pythonStarted: map['pythonStarted'] == true,
      initialized: map['initialized'] == true,
      snapshotLoaded: map['snapshotLoaded'] == true,
    );
  }
}
