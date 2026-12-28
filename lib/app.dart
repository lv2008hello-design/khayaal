import 'package:flutter/material.dart';
import 'controllers/app_scope.dart';
import 'controllers/home_controller.dart';
import 'controllers/library_controller.dart';
import 'controllers/player_controller.dart';
import 'controllers/search_controller.dart';
import 'core/theme/app_theme.dart';
import 'screens/main_shell.dart';
import 'services/audio_sources/audio_source_registry.dart';
import 'services/network_service.dart';

class VelvetMusicApp extends StatelessWidget {
  const VelvetMusicApp({
    super.key,
    required this.sourceRegistry,
    required this.networkService,
    required this.libraryController,
    required this.playerController,
    required this.homeController,
    required this.searchController,
  });

  final AudioSourceRegistry sourceRegistry;
  final NetworkService networkService;
  final LibraryController libraryController;
  final PlayerController playerController;
  final HomeController homeController;
  final MusicSearchController searchController;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      sourceRegistry: sourceRegistry,
      networkService: networkService,
      library: libraryController,
      player: playerController,
      home: homeController,
      search: searchController,
      child: MaterialApp(
        title: 'Khayaal',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        theme: AppTheme.darkTheme,
        darkTheme: AppTheme.darkTheme,
        home: const MainShell(),
      ),
    );
  }
}
