import 'package:flutter/services.dart';

class PolicyEngineException implements Exception {
  PolicyEngineException(this.code, this.message);
  final String code;
  final String message;
}

class PolicyEngineClient {
  static const MethodChannel _channel = MethodChannel('com.example.domainguard/policy_engine');
  Future<Map<String, dynamic>> initializeEngine() => _invokeMap('initializeEngine');
  Future<Map<String, dynamic>> loadPolicySnapshot(Map<String, dynamic> snapshot) => _invokeMap('loadPolicySnapshot', snapshot);
  Future<Map<String, dynamic>> evaluateEvent(Map<String, dynamic> event) => _invokeMap('evaluateEvent', event);
  Future<Map<String, dynamic>> getEngineStatus() => _invokeMap('getEngineStatus');
  Future<Map<String, dynamic>> _invokeMap(String method, [Map<String, dynamic>? arguments]) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(method, arguments);
      if (result == null) throw PolicyEngineException('EMPTY_RESPONSE', 'Native policy engine returned no response');
      return result;
    } on PlatformException catch (error) {
      throw PolicyEngineException(error.code, error.message ?? 'Native policy engine request failed');
    }
  }
}
