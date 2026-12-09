import 'package:flutter/material.dart';

import '../features/applications/applications_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/intent_guard/intent_guard_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/websites/websites_screen.dart';
import 'theme/app_colors.dart';
import 'theme/app_typography.dart';

class ConsoleShell extends StatefulWidget {
  const ConsoleShell({super.key});

  @override
  State<ConsoleShell> createState() => _ConsoleShellState();
}

class _ConsoleShellState extends State<ConsoleShell> {
  int _index = 0;

  void _selectTab(int index) {
    if (_index != index) {
      setState(() => _index = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DashboardScreen(onSwitchTab: _selectTab),
      const WebsitesScreen(),
      const IntentGuardScreen(),
      const ApplicationsScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              _NavTab(
                index: 0,
                currentIndex: _index,
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view,
                label: 'Dashboard',
                onTap: _selectTab,
              ),
              _NavTab(
                index: 1,
                currentIndex: _index,
                icon: Icons.language_outlined,
                activeIcon: Icons.language,
                label: 'Websites',
                onTap: _selectTab,
              ),
              _NavTab(
                index: 2,
                currentIndex: _index,
                icon: Icons.psychology_outlined,
                activeIcon: Icons.psychology,
                label: 'Intent',
                onTap: _selectTab,
              ),
              _NavTab(
                index: 3,
                currentIndex: _index,
                icon: Icons.apps_outlined,
                activeIcon: Icons.apps,
                label: 'Apps',
                onTap: _selectTab,
              ),
              _NavTab(
                index: 4,
                currentIndex: _index,
                icon: Icons.tune_outlined,
                activeIcon: Icons.tune,
                label: 'Settings',
                onTap: _selectTab,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.index,
    required this.currentIndex,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.onTap,
  });

  final int index;
  final int currentIndex;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final selected = index == currentIndex;

    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: selected ? AppColors.ink : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 20,
                color: selected ? AppColors.ink : AppColors.secondaryInk,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label.copyWith(
                  fontSize: 10,
                  letterSpacing: 0.4,
                  color: selected ? AppColors.ink : AppColors.secondaryInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
