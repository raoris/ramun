import 'package:flutter/material.dart';

import 'config.dart';

IconData iconFor(String name) {
  switch (name) {
    case 'ic_home':
      return Icons.home_rounded;
    case 'ic_appointments':
    case 'ic_calendar':
      return Icons.calendar_month_rounded;
    case 'ic_patients':
      return Icons.people_alt_rounded;
    case 'ic_profile':
      return Icons.account_circle_rounded;
    case 'ic_notifications':
      return Icons.notifications_rounded;
    case 'ic_services':
      return Icons.medical_services_rounded;
    case 'ic_therapists':
      return Icons.health_and_safety_rounded;
    case 'ic_registration':
      return Icons.person_add_alt_1_rounded;
    case 'ic_treatment':
      return Icons.healing_rounded;
    case 'ic_exercise':
      return Icons.fitness_center_rounded;
    case 'ic_progress':
      return Icons.show_chart_rounded;
    case 'ic_contact':
      return Icons.contact_support_rounded;
    case 'ic_about':
      return Icons.info_outline_rounded;
    case 'ic_back':
      return Icons.arrow_back_rounded;
    case 'ic_alsefa_logo':
      return Icons.medical_services_rounded;
    case 'ic_banner_physio':
      return Icons.accessibility_new_rounded;
    case 'ic_accessibility':
      return Icons.accessibility_new_rounded;
    case 'ic_schedule':
      return Icons.schedule_rounded;
    case 'ic_finance':
      return Icons.account_balance_wallet_rounded;
    case 'ic_files':
      return Icons.folder_open_rounded;
    case 'ic_backup':
      return Icons.backup_rounded;
    case 'ic_settings':
      return Icons.settings_rounded;
    case 'ic_refresh':
      return Icons.refresh_rounded;
    case 'ic_accounts':
      return Icons.receipt_long_rounded;
    case 'ic_dashboard':
      return Icons.dashboard_rounded;
    case 'ic_phone':
    case 'ic_call':
      return Icons.call_rounded;
    case 'ic_whatsapp':
      return Icons.chat_rounded;
    default:
      return Icons.medical_services_rounded;
  }
}

class AlsefaHeader extends StatelessWidget {
  const AlsefaHeader({
    super.key,
    required this.config,
    required this.onAction,
    this.showBack = false,
    this.onBack,
  });

  final RemoteConfig config;
  final void Function(String) onAction;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final palette = config.palette;
    final header = config.header;
    return Container(
      height: header.height + 16,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: palette.surface,
      child: Row(
        children: [
          if (showBack)
            IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back_rounded, color: palette.primary),
              onPressed: onBack,
            )
          else
            CircleAvatar(
              backgroundColor: palette.primary,
              radius: 15,
              child: Icon(
                iconFor(header.logo),
                size: 17,
                color: palette.onPrimary,
              ),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  header.brand,
                  style: TextStyle(
                    color: palette.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  header.subtitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.muted, fontSize: 9),
                ),
              ],
            ),
          ),
          if (header.showNotification)
            Stack(
              children: [
                IconButton(
                  tooltip: 'Notifications',
                  icon: Icon(Icons.notifications_none_rounded, color: palette.primary),
                  onPressed: () => onAction(header.notificationAction),
                ),
                Positioned(
                  right: 11,
                  top: 9,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: Colors.red.shade600,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class AlsefaBottomNav extends StatelessWidget {
  const AlsefaBottomNav({
    super.key,
    required this.config,
    required this.current,
    required this.onNavigate,
  });

  final RemoteConfig config;
  final String current;
  final void Function(String) onNavigate;

  @override
  Widget build(BuildContext context) {
    final items = config.bottomNavigation.items.where((item) => item.visible).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final index = items.indexWhere((item) => item.id == current);
    final palette = config.palette;
    return SizedBox(
      height: config.bottomNavigation.height + 12,
      child: NavigationBar(
        height: config.bottomNavigation.height + 12,
        backgroundColor: palette.surface.withOpacity(
          config.bottomNavigation.backgroundOpacity.clamp(0.0, 1.0).toDouble(),
        ),
        indicatorColor: palette.primary.withOpacity(0.14),
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (value) => onNavigate(items[value].action),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: items
            .map(
              (item) => NavigationDestination(
                icon: Icon(iconFor(item.icon)),
                selectedIcon: Icon(iconFor(item.icon), color: palette.primary),
                label: item.label,
              ),
            )
            .toList(),
      ),
    );
  }
}

class AlsefaRail extends StatelessWidget {
  const AlsefaRail({
    super.key,
    required this.config,
    required this.current,
    required this.extended,
    required this.onNavigate,
  });

  final RemoteConfig config;
  final String current;
  final bool extended;
  final void Function(String) onNavigate;

  @override
  Widget build(BuildContext context) {
    final items = config.bottomNavigation.items.where((item) => item.visible).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final index = items.indexWhere((item) => item.id == current);
    final palette = config.palette;
    return NavigationRail(
      backgroundColor: palette.surface,
      extended: extended,
      selectedIndex: index < 0 ? 0 : index,
      labelType: extended
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      onDestinationSelected: (value) => onNavigate(items[value].action),
      selectedIconTheme: IconThemeData(color: palette.primary),
      selectedLabelTextStyle: TextStyle(color: palette.primary, fontSize: 11),
      unselectedLabelTextStyle: TextStyle(color: palette.muted, fontSize: 11),
      destinations: items
          .map(
            (item) => NavigationRailDestination(
              icon: Icon(iconFor(item.icon)),
              selectedIcon: Icon(iconFor(item.icon), color: palette.primary),
              label: Text(item.label),
            ),
          )
          .toList(),
    );
  }
}
