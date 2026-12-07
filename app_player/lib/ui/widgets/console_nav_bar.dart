import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tokens.dart';

/// Persistent player navigation shell. The host injects navigation callbacks;
/// the bar only reads the current path to highlight the active destination.
class ConsoleNavBar extends StatelessWidget {
  const ConsoleNavBar({
    super.key,
    this.onHome,
    this.onMap,
    this.onShop,
    this.onRanks,
  });

  final VoidCallback? onHome;
  final VoidCallback? onMap;
  final VoidCallback? onShop;
  final VoidCallback? onRanks;

  static const _items = <_NavItem>[
    _NavItem(
      label: 'HOME',
      tooltip: 'Home',
      icon: Icons.home_outlined,
      path: '/',
      callback: _NavDestination.home,
    ),
    _NavItem(
      label: 'MAP',
      tooltip: 'Map',
      icon: Icons.map_outlined,
      path: '/map',
      callback: _NavDestination.map,
    ),
    _NavItem(
      label: 'SHOP',
      tooltip: 'Shop',
      icon: Icons.storefront_outlined,
      path: '/shop',
      callback: _NavDestination.shop,
    ),
    _NavItem(
      label: 'RANKS',
      tooltip: 'Leaderboard',
      icon: Icons.leaderboard_outlined,
      path: '/leaderboard',
      callback: _NavDestination.ranks,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final path = router?.state.uri.path;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: OpsColors.panel,
        border: Border(
          top: BorderSide(
            color: OpsColors.outline,
            width: OpsRadii.outlineWidth,
          ),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (final item in _items)
                Expanded(
                  child: _NavBarItem(
                    item: item,
                    selected: path == item.path,
                    onTap: switch (item.callback) {
                      _NavDestination.home => onHome,
                      _NavDestination.map => onMap,
                      _NavDestination.shop => onShop,
                      _NavDestination.ranks => onRanks,
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _NavDestination { home, map, shop, ranks }

class _NavItem {
  const _NavItem({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.path,
    required this.callback,
  });

  final String label;
  final String tooltip;
  final IconData icon;
  final String path;
  final _NavDestination callback;
}

class _NavBarItem extends StatelessWidget {
  const _NavBarItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? OpsColors.cyan : OpsColors.muted;

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: item.tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: item.tooltip,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: 3,
                color: selected ? OpsColors.cyan : Colors.transparent,
              ),
              const SizedBox(height: 7),
              Icon(item.icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OpsType.labelLarge.copyWith(
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: color,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
