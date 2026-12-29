import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../screens/search_screen.dart';
import '../screens/settings_screen.dart';
import 'mini_player.dart';

/// MainShell owns the controller; nested pages return to its existing tabs.
class KhayaalNavigation {
  KhayaalNavigation._();

  static TabController? controller;
  static int get currentIndex => controller?.index ?? 0;

  static void goToTab(BuildContext context, int index) {
    final tabs = controller;
    if (tabs == null) return;
    tabs.animateTo(index);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}

class KhayaalWordmark extends StatelessWidget {
  const KhayaalWordmark({super.key, this.width = 116});
  final double width;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/stitch/khayaal_wordmark.png',
    width: width,
    fit: BoxFit.contain,
    semanticLabel: 'KHAYAAL',
  );
}

class KhayaalHeader extends StatelessWidget {
  const KhayaalHeader({super.key, this.searchOpen = false, this.settingsOpen = false});
  final bool searchOpen;
  final bool settingsOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
    child: Row(
      children: [
        Image.asset('assets/stitch/header_dragon.png',
          width: 43, height: 51, fit: BoxFit.contain, excludeFromSemantics: true),
        const SizedBox(width: 8),
        const Expanded(child: Center(child: FittedBox(
          fit: BoxFit.scaleDown, child: KhayaalWordmark(),
        ))),
        const SizedBox(width: 8),
        _HeaderButton(
          icon: Icons.search_rounded, label: 'Search',
          onPressed: searchOpen ? null : () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const SearchScreen())),
        ),
        const SizedBox(width: 6),
        _HeaderButton(
          icon: Icons.settings_outlined, label: 'Settings',
          onPressed: settingsOpen ? null : () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
        ),
      ],
    ),
  );
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.label, this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label, onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppTheme.surface,
      foregroundColor: Colors.white,
      disabledForegroundColor: AppTheme.textSecondary,
      disabledBackgroundColor: AppTheme.surface,
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 21),
  );
}

class KhayaalTabBar extends StatelessWidget {
  const KhayaalTabBar({super.key, this.controller, this.onTap});
  final TabController? controller;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppTheme.navigationBackground,
      borderRadius: BorderRadius.circular(32),
      border: Border.all(color: AppTheme.divider.withValues(alpha: .5)),
    ),
    child: TabBar(
      controller: controller,
      onTap: onTap,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: BoxDecoration(
        color: AppTheme.selectedSurface,
        boxShadow: const [BoxShadow(color: Colors.black54,
          blurRadius: 8, offset: Offset(2, 3))],
        borderRadius: BorderRadius.circular(24),
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      labelColor: Colors.white,
      unselectedLabelColor: AppTheme.textSecondary,
      labelStyle: const TextStyle(fontFamily: 'KhayaalSerif',
        fontSize: 12, fontWeight: FontWeight.w600),
      tabs: const [
        _NavTab('Home', Icons.home_rounded),
        _NavTab('Downloads', Icons.download_rounded),
        _NavTab('Playlists', Icons.queue_music_rounded),
        _NavTab('Favourites', Icons.favorite_border_rounded),
      ],
    ),
  );
}

class _NavTab extends StatelessWidget {
  const _NavTab(this.label, this.icon);
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Tab(height: 48, child: Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: 17),
      const SizedBox(height: 3),
      FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    ],
  ));
}

/// Consistent header and navigation for the detail screens.
/// The mini player occupies its own space so text never scrolls underneath it.
class KhayaalPage extends StatelessWidget {
  const KhayaalPage({
    super.key, required this.body, this.showMiniPlayer = true,
    this.searchOpen = false, this.settingsOpen = false,
  });
  final Widget body;
  final bool showMiniPlayer;
  final bool searchOpen;
  final bool settingsOpen;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    initialIndex: KhayaalNavigation.currentIndex,
    child: Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(children: [
          if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
            KhayaalHeader(searchOpen: searchOpen, settingsOpen: settingsOpen),
            KhayaalTabBar(onTap: (index) => KhayaalNavigation.goToTab(context, index)),
          ],
          Expanded(child: body),
          if (showMiniPlayer && MediaQuery.viewInsetsOf(context).bottom == 0)
            const MiniPlayer(),
        ]),
      ),
    ),
  );
}
