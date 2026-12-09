import 'package:flutter/material.dart';

import '../features/activity/activity_screen.dart';
import '../features/categories/categories_screen.dart';
import '../features/developer_tools/engine_console_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/permissions/permissions_screen.dart';
import '../features/schedules/schedules_screen.dart';
import '../features/security/security_screen.dart';
import 'shell.dart';

abstract final class AppRoutes {
  static const String home = '/';
  static const String categories = '/categories';
  static const String schedules = '/schedules';
  static const String activity = '/activity';
  static const String security = '/security';
  static const String permissions = '/permissions';
  static const String onboarding = '/onboarding';
  static const String developerEngine = '/developer/engine';

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => switch (settings.name) {
        home => const ConsoleShell(),
        categories => const CategoriesScreen(),
        schedules => const SchedulesScreen(),
        activity => const ActivityScreen(),
        security => const SecurityScreen(),
        permissions => const PermissionsScreen(),
        onboarding => const OnboardingScreen(),
        developerEngine => const EngineConsoleScreen(),
        _ => const ConsoleShell(),
      },
    );
  }
}
