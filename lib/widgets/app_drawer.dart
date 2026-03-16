import 'package:flutter/material.dart';

enum AppDrawerDestination {
  home,
  portfolio,
  exploreStocks,
  notifications,
  profile,
  settings,
}

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.selectedDestination,
    required this.onDestinationSelected,
    required this.onLogout,
  });

  final AppDrawerDestination? selectedDestination;
  final ValueChanged<AppDrawerDestination> onDestinationSelected;
  final VoidCallback onLogout;

  static const List<_DrawerItemData> _primaryItems = <_DrawerItemData>[
    _DrawerItemData(
      destination: AppDrawerDestination.home,
      icon: Icons.home,
      label: 'Home',
    ),
    _DrawerItemData(
      destination: AppDrawerDestination.portfolio,
      icon: Icons.show_chart,
      label: 'My Portfolio',
    ),
    _DrawerItemData(
      destination: AppDrawerDestination.exploreStocks,
      icon: Icons.search,
      label: 'Explore Stocks',
    ),
    _DrawerItemData(
      destination: AppDrawerDestination.notifications,
      icon: Icons.notifications,
      label: 'Notifications',
    ),
    _DrawerItemData(
      destination: AppDrawerDestination.profile,
      icon: Icons.person,
      label: 'Profile',
    ),
    _DrawerItemData(
      destination: AppDrawerDestination.settings,
      icon: Icons.settings,
      label: 'Settings',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Drawer(
      backgroundColor: const Color(0xFF040914),
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          DrawerHeader(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  theme.colorScheme.primary.withValues(alpha: 0.22),
                  const Color(0xFF08121D),
                  const Color(0xFF03060C),
                ],
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Text(
                  'InvestIQ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Smart Investing',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          ..._primaryItems.map((_DrawerItemData item) {
            return _DrawerTile(
              icon: item.icon,
              label: item.label,
              selected: item.destination == selectedDestination,
              onTap: () {
                Navigator.of(context).pop();
                onDestinationSelected(item.destination);
              },
            );
          }),
          const Divider(
            height: 32,
            indent: 16,
            endIndent: 16,
            color: Color(0x1FFFFFFF),
          ),
          _DrawerTile(
            icon: Icons.logout,
            label: 'Logout',
            selected: false,
            color: const Color(0xFFF87171),
            onTap: () {
              Navigator.of(context).pop();
              onLogout();
            },
          ),
        ],
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color activeColor = color ?? const Color(0xFF22C55E);
    final Color foregroundColor = selected ? activeColor : Colors.white;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        selected: selected,
        selectedTileColor: activeColor.withValues(alpha: 0.14),
        leading: Icon(icon, color: foregroundColor),
        title: Text(
          label,
          style: TextStyle(
            color: foregroundColor,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

class _DrawerItemData {
  const _DrawerItemData({
    required this.destination,
    required this.icon,
    required this.label,
  });

  final AppDrawerDestination destination;
  final IconData icon;
  final String label;
}
