import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import '../controllers/app_scope.dart';
import '../controllers/player_controller.dart';
import '../core/theme/app_theme.dart';
import '../widgets/mini_player.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'settings_screen.dart';
import 'downloads_screen.dart';
import 'search_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {

  DateTime? _lastShownErrorTime;
  bool _initialized = false;
  PlayerController? _player;

  static const _screens = <Widget>[
    HomeScreen(),
    DownloadsScreen(),
    LibraryScreen(),
    LibraryScreen(favourites: true),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final scope = AppScope.of(context);
      _player = scope.player;
      _player!.addListener(_handlePlayerFeedback);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) scope.home.load();
      });
    }
  }

  void _handlePlayerFeedback() {
    if (!mounted) return;
    final player = _player;
    if (player == null) return;

    final status = player.statusMessage;
    if (status != null) {
      player.consumeStatusMessage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(status),
          duration: const Duration(seconds: 2),
        ),
      );
    }

    final error = player.lastError;
    if (error != null && error.timestamp != _lastShownErrorTime) {
      _lastShownErrorTime = error.timestamp;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppTheme.surfaceElevated,
          action: error.canRetry
              ? SnackBarAction(
                  label: 'Retry',
                  textColor: AppTheme.primarySoft,
                  onPressed: player.retryCurrentTrack,
                )
              : null,
        ),
      );
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_handlePlayerFeedback);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _screens.length,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(decoration: BoxDecoration(gradient: AppTheme.heroGradient)),
            SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(children: [
                    Image.asset('assets/stitch/header_dragon.png',
                      width: 48, height: 58, fit: BoxFit.contain,
                      excludeFromSemantics: true),
                    const SizedBox(width: 12),
                    Expanded(child: FittedBox(
                      alignment: Alignment.center,
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Text('KHAYAAL', style: TextStyle(
                          fontFamily: 'KhayaalSans', fontWeight: FontWeight.bold, fontSize: 13,
                          letterSpacing: 2.5, color: AppTheme.textPrimary)),
                      ]),
                    )),
                    _HeaderButton(icon: Icons.search_rounded, label: 'Search',
                      onPressed: () => Navigator.push(context,
                        MaterialPageRoute<void>(builder: (_) => const _SearchPage()))),
                    const SizedBox(width: 8),
                    _HeaderButton(icon: Icons.settings_outlined, label: 'Settings',
                      onPressed: () => Navigator.push(context,
                        MaterialPageRoute<void>(builder: (_) => const SettingsScreen()))),
                  ]),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xff151619),
                    borderRadius: BorderRadius.circular(32)),
                  child: TabBar(
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color(0xff2a2b2e), Color(0xff1b1c1f)]),
                      boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 10, offset: Offset(3, 4))],
                      borderRadius: BorderRadius.circular(24)),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                    labelColor: Colors.white,
                    unselectedLabelColor: AppTheme.textSecondary,
                    labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    tabs: const [
                      _NavTab('Home', Icons.home_rounded),
                      _NavTab('Downloads', Icons.download_rounded),
                      _NavTab('Playlists', Icons.queue_music_rounded),
                      _NavTab('Favourites', Icons.favorite_border_rounded),
                    ],
                  ),
                ),
                Expanded(child: Stack(children: [
                  Positioned.fill(child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {...ScrollConfiguration.of(context).dragDevices,
                        PointerDeviceKind.mouse},
                    ),
                    child: const TabBarView(children: _screens),
                  )),
                  const Positioned(left: 0, right: 0, bottom: 0, child: MiniPlayer()),
                ])),
              ],
            ),
          ),
          ],
        ),
      ),
    );
  }
}

class _SearchPage extends StatelessWidget {
  const _SearchPage();
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(child: Stack(children: [
      Positioned.fill(child: SearchScreen()),
      Positioned(left: 0, right: 0, bottom: 0, child: MiniPlayer()),
    ])),
  );
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label, onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppTheme.surface.withValues(alpha: .85),
      foregroundColor: AppTheme.textPrimary,
      elevation: 6, shadowColor: Colors.black, minimumSize: const Size(44, 44)),
    icon: Icon(icon, size: 21),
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
