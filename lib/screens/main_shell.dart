import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import '../controllers/app_scope.dart';
import '../controllers/player_controller.dart';
import '../core/theme/app_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/khayaal_chrome.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'downloads_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _screens.length, vsync: this);
    KhayaalNavigation.controller = _tabs;
  }

  DateTime? _lastShownErrorTime;
  bool _initialized = false;
  PlayerController? _player;

  static const _screens = <Widget>[
    _RetainedTab(child: HomeScreen()),
    _RetainedTab(child: DownloadsScreen()),
    _RetainedTab(child: LibraryScreen()),
    _RetainedTab(child: LibraryScreen(favourites: true)),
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
    if (KhayaalNavigation.controller == _tabs) KhayaalNavigation.controller = null;
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
        child: SafeArea(
          child: Column(
            children: [
              const KhayaalHeader(),
              KhayaalTabBar(controller: _tabs),
              Expanded(child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {...ScrollConfiguration.of(context).dragDevices,
                      PointerDeviceKind.mouse},
                  ),
                  child: TabBarView(controller: _tabs, children: _screens),
                )),
              const MiniPlayer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _RetainedTab extends StatefulWidget {
  const _RetainedTab({required this.child});
  final Widget child;

  @override
  State<_RetainedTab> createState() => _RetainedTabState();
}

class _RetainedTabState extends State<_RetainedTab>
    with AutomaticKeepAliveClientMixin<_RetainedTab> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
