import 'widgets/offline_files.dart' show recentAudio;
import 'dart:async';
import 'services/artwork_cache.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app.dart';
import 'controllers/home_controller.dart';
import 'controllers/library_controller.dart';
import 'controllers/player_controller.dart';
import 'controllers/search_controller.dart';
import 'services/audio/music_audio_handler.dart';
import 'services/audio_sources/audio_source_registry.dart';
import 'services/audio_sources/newpipe_audio_source.dart';
import 'services/network_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF14141B),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final storage = await StorageService.create();
  unawaited(recentAudio.maintain().catchError((Object e) {
    debugPrint('Temporary audio cleanup failed: ${e.runtimeType}');
  }));
  unawaited(artworkCache.maintain().catchError((Object e) { debugPrint('Artwork cleanup failed: $e'); }));
  final networkService = NetworkService();
  await networkService.init();

  // YouTube via NewPipeExtractor v0.27.1 (audio-only) is the sole source.
  final sourceRegistry = AudioSourceRegistry(
    sources: [
      NewPipeAudioSource(),
    ],
    initialSourceId: NewPipeAudioSource.sourceIdValue,
  );

  final audioHandler = await AudioService.init(
    builder: MusicAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.music_app.channel.audio',
      androidNotificationChannelName: 'Khayaal Music Playback',
      androidNotificationChannelDescription:
          'Media playback controls for Khayaal authorized audio sources',
      androidNotificationIcon: 'drawable/ic_music_notification',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  final libraryController = LibraryController(storage);
  final playerController = PlayerController(
    audioHandler: audioHandler,
    sourceRegistry: sourceRegistry,
    storage: storage,
    networkService: networkService,
  );
  playerController.onStarted = (track) {
    unawaited(artworkCache.markPlayed(track.artworkUrl));
    unawaited(libraryController.rememberPlay(track));
  };
  final homeController = HomeController(
    sourceRegistry: sourceRegistry,
    networkService: networkService,
    libraryController: libraryController,
  );
  final searchController = MusicSearchController(
    sourceRegistry: sourceRegistry,
    networkService: networkService,
  );

  runApp(
    VelvetMusicApp(
      sourceRegistry: sourceRegistry,
      networkService: networkService,
      libraryController: libraryController,
      playerController: playerController,
      homeController: homeController,
      searchController: searchController,
    ),
  );
}
