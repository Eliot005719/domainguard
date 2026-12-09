import 'package:flutter/material.dart';

import '../core/services/policy_store.dart';
import '../core/services/policy_store_scope.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class DomainGuardApp extends StatefulWidget {
  const DomainGuardApp({super.key});

  @override
  State<DomainGuardApp> createState() => _DomainGuardAppState();
}

class _DomainGuardAppState extends State<DomainGuardApp>
    with WidgetsBindingObserver {
  final PolicyStore _store = PolicyStore();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.initializeAndSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _store.refreshPermissions();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PolicyStoreScope(
      store: _store,
      child: MaterialApp(
        title: 'DomainGuard',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        initialRoute: AppRoutes.home,
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    );
  }
}
