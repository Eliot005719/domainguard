import 'package:flutter/material.dart';

import 'policy_store.dart';

/// InheritedNotifier providing reactive access to [PolicyStore] without extra dependencies.
class PolicyStoreScope extends InheritedNotifier<PolicyStore> {
  const PolicyStoreScope({
    super.key,
    required PolicyStore store,
    required super.child,
  }) : super(notifier: store);

  static PolicyStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PolicyStoreScope>();
    assert(scope != null, 'PolicyStoreScope not found in widget tree');
    return scope!.notifier!;
  }
}
