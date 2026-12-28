import 'package:flutter/widgets.dart';
import '../services/audio_sources/audio_source_registry.dart';
import '../services/network_service.dart';
import 'home_controller.dart';
import 'library_controller.dart';
import 'player_controller.dart';
import 'search_controller.dart';

/// Lightweight dependency container for sharing app controllers without extra packages.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.sourceRegistry,
    required this.networkService,
    required this.library,
    required this.player,
    required this.home,
    required this.search,
    required super.child,
  });

  final AudioSourceRegistry sourceRegistry;
  final NetworkService networkService;
  final LibraryController library;
  final PlayerController player;
  final HomeController home;
  final MusicSearchController search;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in widget tree.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
