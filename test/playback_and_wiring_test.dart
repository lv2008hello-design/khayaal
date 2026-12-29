import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:music_app/app.dart';
import 'package:music_app/controllers/home_controller.dart';
import 'package:music_app/controllers/library_controller.dart';
import 'package:music_app/controllers/player_controller.dart';
import 'package:music_app/controllers/search_controller.dart';
import 'package:music_app/core/errors/app_exceptions.dart';
import 'package:music_app/models/artist.dart';
import 'package:music_app/models/music_collection.dart';
import 'package:music_app/models/resolved_audio_url.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/audio/music_audio_handler.dart';
import 'package:music_app/services/audio_sources/audio_source.dart';
import 'package:music_app/services/audio_sources/audio_source_registry.dart';
import 'package:music_app/services/audio_sources/newpipe_audio_source.dart';
import 'package:music_app/services/network_service.dart';
import 'package:music_app/services/storage_service.dart';
import 'package:music_app/widgets/offline_files.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubNetwork extends NetworkService {
  _StubNetwork({this.online = true});
  bool online;
  @override
  bool get isOnline => online;
  @override
  Future<bool> checkOnline() async => online;
}

class _MockAudioSource implements AudioSource {
  _MockAudioSource({
    this.tracks = const [],
    this.allowDownloads = false,
  });

  final List<Track> tracks;
  final bool allowDownloads;

  @override
  String get id => 'newpipe';
  @override
  String get displayName => 'YouTube';
  @override
  String get description => 'Mocked production-interface source for tests';
  @override
  String get authorizationNote => 'Test mock only';
  @override
  bool get isEnabled => true;
  @override
  bool get isConfigured => true;
  @override
  bool get supportsBrowseFeeds => true;
  @override
  bool get supportsDownloads => allowDownloads;

  @override
  Future<List<Track>> getPopularTracks({int limit = 7}) async =>
      tracks.take(limit).toList();
  @override
  Future<List<Track>> getRecommendedTracks({String? genre, int limit = 7}) async =>
      tracks.take(limit).toList();
  @override
  Future<List<MusicCollection>> getFeaturedPlaylists({int limit = 15}) async =>
      const [];
  @override
  Future<List<Track>> getCollectionTracks(String collectionId, {int limit = 50}) async =>
      const [];
  @override
  Future<List<Track>> getArtistTracks(String artistId, {int limit = 20}) async =>
      const [];
  @override
  Future<SourceSearchResult> search(String query, {int limit = 7}) async =>
      SourceSearchResult(tracks: await searchTracks(query, limit: limit), sourceId: id);
  @override
  Future<List<Track>> searchTracks(String query, {int limit = 7}) async {
    final q = query.trim().toLowerCase();
    return tracks
        .where((t) => '${t.title} ${t.artistName}'.toLowerCase().contains(q))
        .take(limit)
        .toList();
  }
  @override
  Future<List<Artist>> searchArtists(String query, {int limit = 15}) async =>
      const [];
  @override
  Future<List<MusicCollection>> searchCollections(String query, {int limit = 15}) async =>
      const [];

  @override
  Future<ResolvedAudioUrl> resolveStreamUrl(Track track) async {
    final now = DateTime.now();
    return ResolvedAudioUrl(
      trackKey: track.uniqueKey,
      sourceId: track.sourceId,
      url: 'https://rr1---sn-test.googlevideo.com/videoplayback?mime=audio%2Fmp4&id=${track.id}',
      fetchedAt: now,
      expiresAt: now,
      headers: const {'User-Agent': NewPipeAudioSource.defaultUserAgent},
      mimeType: 'audio/mp4',
      format: 'M4A',
      bitrate: 128,
      itag: 140,
    );
  }

  @override
  Future<ResolvedAudioUrl> resolveDownloadUrl(Track track) =>
      resolveStreamUrl(track);
}

class _FakePlayer extends Fake implements ja.AudioPlayer {
  @override
  ja.ProcessingState get processingState => ja.ProcessingState.ready;
}

class _ThresholdAudioHandler extends Fake implements MusicAudioHandler {
  final positionController = StreamController<Duration>.broadcast(sync: true);
  final bufferedController = StreamController<Duration>.broadcast(sync: true);
  final durationController = StreamController<Duration?>.broadcast(sync: true);
  final stateController = StreamController<ja.PlayerState>.broadcast(sync: true);

  final _fakePlayer = _FakePlayer();
  final loadedTrackIds = <String>[];
  final seeks = <Duration>[];

  @override
  Future<void> Function()? onSkipToNext;
  @override
  Future<void> Function()? onSkipToPrevious;
  @override
  Future<void> Function(int index)? onSkipToQueueIndex;
  @override
  Future<void> Function(AudioServiceRepeatMode mode)? onSetRepeatMode;
  @override
  Future<void> Function(AudioServiceShuffleMode mode)? onSetShuffleMode;
  @override
  Future<void> Function()? onTrackCompleted;
  @override
  void Function(Object error)? onPlaybackError;

  @override
  ja.AudioPlayer get player => _fakePlayer;
  @override
  Stream<Duration> get positionStream => positionController.stream;
  @override
  Stream<Duration> get bufferedPositionStream => bufferedController.stream;
  @override
  Stream<Duration?> get durationStream => durationController.stream;
  @override
  Stream<ja.PlayerState> get playerStateStream => stateController.stream;
  @override
  bool get isPlaying => false;

  @override
  Future<void> cancelPreparation() async {}
  @override
  Future<void> setPlayerVolume(double volume) async {}
  @override
  void setShuffleModeState(AudioServiceShuffleMode mode) {}
  @override
  void setRepeatModeState(AudioServiceRepeatMode mode) {}
  @override
  void syncQueueMetadata(List<Track> tracks, int currentIndex) {}

  @override
  Future<void> loadAndPlay({
    required Track track,
    required String streamUrl,
    Map<String, String> headers = const {},
    Duration startPosition = Duration.zero,
  }) async {
    loadedTrackIds.add(track.id);
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
  }

  Future<void> close() async {
    await positionController.close();
    await bufferedController.close();
    await durationController.close();
    await stateController.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const trackA = Track(
    id: 'vidAAAAAAA1',
    sourceId: 'newpipe',
    title: 'First Song',
    artistName: 'Artist One',
    duration: Duration(seconds: 180),
    sourcePageUrl: 'https://www.youtube.com/watch?v=vidAAAAAAA1',
  );
  const trackB = Track(
    id: 'vidBBBBBBB2',
    sourceId: 'newpipe',
    title: 'Second Song',
    artistName: 'Artist Two',
    duration: Duration(seconds: 210),
    sourcePageUrl: 'https://www.youtube.com/watch?v=vidBBBBBBB2',
  );

  group('Previous-track threshold consistency (single 5s source of truth)', () {
    test('PlayerController uses MusicAudioHandler.skipToPreviousThreshold (5s)',
        () async {
      SharedPreferences.setMockInitialValues({});
      final handler = _ThresholdAudioHandler();
      final network = _StubNetwork(online: true);
      final registry = AudioSourceRegistry(sources: [_MockAudioSource()]);
      final player = PlayerController(
        audioHandler: handler,
        sourceRegistry: registry,
        storage: await StorageService.create(),
        networkService: network,
      );
      addTearDown(() async {
        player.dispose();
        await handler.close();
        await network.dispose();
      });

      expect(
        MusicAudioHandler.skipToPreviousThreshold,
        const Duration(seconds: 5),
      );

      await player.playQueue([trackA, trackB], startIndex: 0);
      handler.positionController.add(const Duration(seconds: 4));
      await player.seek(const Duration(seconds: 4));
      expect(player.hasPrevious, isFalse);

      await player.seek(const Duration(seconds: 6));
      expect(player.hasPrevious, isTrue);

      handler.seeks.clear();
      handler.loadedTrackIds.clear();
      await player.jumpToQueueIndex(1);
      await player.seek(const Duration(seconds: 4));
      handler.seeks.clear();
      handler.loadedTrackIds.clear();

      // At 4s (> 3s, <= 5s), skipToPrevious must move to trackA, NOT restart trackB.
      await handler.onSkipToPrevious!();
      expect(player.currentIndex, 0);
      expect(handler.loadedTrackIds, [trackA.id]);
      expect(handler.seeks, isEmpty);

      // At 6s (> 5s), skipToPrevious must seek to 0:00 and stay on trackB.
      await player.jumpToQueueIndex(1);
      await player.seek(const Duration(seconds: 6));
      handler.seeks.clear();
      handler.loadedTrackIds.clear();

      await player.skipToPrevious();
      expect(player.currentIndex, 1);
      expect(handler.seeks, [Duration.zero]);
      expect(handler.loadedTrackIds, isEmpty);
    });
  });

  group('Direct HTTPS request headers (no cleartext local proxy)', () {
    test('MusicAudioHandler sends direct HTTPS URI and User-Agent without localhost proxy',
        () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const mainChannel = MethodChannel('com.ryanheise.just_audio.methods');
      const sessionChannel = MethodChannel('com.ryanheise.audio_session');
      const effectsChannel =
          MethodChannel('com.example.music_app/audio_effects');

      String? playerId;
      Map<dynamic, dynamic>? capturedLoadArgs;
      MethodChannel? playerChannel;
      MethodChannel? eventsChannel;
      MethodChannel? dataChannel;

      messenger.setMockMethodCallHandler(sessionChannel, (call) async {
        if (call.method == 'setActive') return true;
        return null;
      });
      messenger.setMockMethodCallHandler(effectsChannel, (call) async => true);
      messenger.setMockMethodCallHandler(mainChannel, (call) async {
        if (call.method == 'init') {
          final args = call.arguments as Map<dynamic, dynamic>;
          playerId = args['id'] as String;
          playerChannel =
              MethodChannel('com.ryanheise.just_audio.methods.$playerId');
          eventsChannel =
              MethodChannel('com.ryanheise.just_audio.events.$playerId');
          dataChannel =
              MethodChannel('com.ryanheise.just_audio.data.$playerId');
          messenger.setMockMethodCallHandler(eventsChannel!, (eCall) async => null);
          messenger.setMockMethodCallHandler(dataChannel!, (dCall) async => null);
          messenger.setMockMethodCallHandler(playerChannel!, (pCall) async {
            if (pCall.method == 'load') {
              capturedLoadArgs = pCall.arguments as Map<dynamic, dynamic>;
              unawaited(Future<void>.microtask(() {
                messenger.handlePlatformMessage(
                  'com.ryanheise.just_audio.events.$playerId',
                  const StandardMethodCodec().encodeSuccessEnvelope(
                    <String, dynamic>{
                      'processingState': 3, // ProcessingState.ready
                      'updateTime': 0,
                      'updatePosition': 0,
                      'bufferedPosition': 0,
                      'duration': 180000000,
                      'currentIndex': 0,
                    },
                  ),
                  (_) {},
                );
              }));
              return {'duration': 180000000};
            }
            if (pCall.method == 'play') {
              return <String, dynamic>{};
            }
            return <String, dynamic>{};
          });
          return <String, dynamic>{};
        }
        if (call.method == 'disposePlayer' ||
            call.method == 'disposeAllPlayers') {
          return <String, dynamic>{};
        }
        return <String, dynamic>{};
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(mainChannel, null);
        messenger.setMockMethodCallHandler(sessionChannel, null);
        messenger.setMockMethodCallHandler(effectsChannel, null);
        if (playerChannel != null) {
          messenger.setMockMethodCallHandler(playerChannel!, null);
        }
        if (eventsChannel != null) {
          messenger.setMockMethodCallHandler(eventsChannel!, null);
        }
        if (dataChannel != null) {
          messenger.setMockMethodCallHandler(dataChannel!, null);
        }
      });

      expect(MusicAudioHandler.useProxyForRequestHeaders, isFalse);

      final handler = MusicAudioHandler();
      addTearDown(() => handler.disposeResources());

      // Wait one microtask tick for MusicAudioHandler._init() to finish configuring AudioSession.
      await Future<void>.delayed(Duration.zero);

      const targetUrl =
          'https://rr1---sn-test.googlevideo.com/videoplayback?mime=audio%2Fmp4&id=abc';
      await handler.loadAndPlay(
        track: trackA,
        streamUrl: targetUrl,
        headers: const {'User-Agent': NewPipeAudioSource.defaultUserAgent},
      );

      expect(capturedLoadArgs, isNotNull);
      final rootSource = capturedLoadArgs!['audioSource'] as Map<dynamic, dynamic>;
      final source = rootSource['children'] is List
          ? (rootSource['children'] as List).first as Map<dynamic, dynamic>
          : rootSource;
      final uri = source['uri'] as String;
      final headers = source['headers'] as Map<dynamic, dynamic>?;

      expect(uri, targetUrl);
      expect(uri, startsWith('https://'));
      expect(uri, isNot(contains('127.0.0.1')));
      expect(headers?['User-Agent'], NewPipeAudioSource.defaultUserAgent);
    });
  });

  group('Production service wiring, navigation, search, library & offline', () {
    testWidgets('VelvetMusicApp mounts MainShell and switches across all 4 tabs',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final network = _StubNetwork(online: true);
      final registry = AudioSourceRegistry(
        sources: [_MockAudioSource(tracks: const [trackA, trackB])],
        initialSourceId: 'newpipe',
      );
      final handler = _ThresholdAudioHandler();
      final library = LibraryController(storage);
      final player = PlayerController(
        audioHandler: handler,
        sourceRegistry: registry,
        storage: storage,
        networkService: network,
      );
      final home = HomeController(
        sourceRegistry: registry,
        networkService: network,
        libraryController: library,
      );
      final search = MusicSearchController(
        sourceRegistry: registry,
        networkService: network,
      );
      addTearDown(() async {
        player.dispose();
        home.dispose();
        search.dispose();
        library.dispose();
        await handler.close();
        await network.dispose();
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('velvet/local_audio'),
        (call) async => const <dynamic>[],
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('velvet/local_audio'),
          null,
        );
      });

      await tester.pumpWidget(
        VelvetMusicApp(
          sourceRegistry: registry,
          networkService: network,
          libraryController: library,
          playerController: player,
          homeController: home,
          searchController: search,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('First Song'), findsWidgets);

      await tester.tap(find.text('Downloads'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Refresh device audio'), findsOneWidget);
      expect(find.text('On this device'), findsOneWidget);

      await tester.tap(find.text('Playlists'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Favourites'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });

    test('MusicSearchController handles online results and offline errors',
        () async {
      final network = _StubNetwork(online: true);
      final registry = AudioSourceRegistry(
        sources: [_MockAudioSource(tracks: const [trackA, trackB])],
        initialSourceId: 'newpipe',
      );
      final search = MusicSearchController(
        sourceRegistry: registry,
        networkService: network,
      );
      addTearDown(() async {
        search.dispose();
        await network.dispose();
      });

      await search.search('Second');
      expect(search.errorMessage, isNull);
      expect(search.tracks, hasLength(1));
      expect(search.tracks.single.id, trackB.id);

      // Offline search surfaces a clear error; prior results remain visible until cleared.
      network.online = false;
      await search.search('First');
      expect(search.errorMessage, const NoInternetException().userMessage);
      expect(search.tracks.single.id, trackB.id);

      // Fresh offline search starts with empty results and reports the error.
      search.clear();
      await search.search('First');
      expect(search.tracks, isEmpty);
      expect(search.errorMessage, const NoInternetException().userMessage);
    });

    test('LibraryController persists playlists and favourites independently',
        () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.create();
      final library = LibraryController(storage);

      await library.toggleLike(trackA);
      final playlist = await library.createPlaylist(
        name: 'Road Trip',
        description: 'Late night songs',
      );
      expect(await library.addTrackToPlaylist(playlist.id, trackB), isTrue);

      final restored = LibraryController(storage);
      expect(restored.isLiked(trackA), isTrue);
      expect(restored.isLiked(trackB), isFalse);
      expect(restored.userPlaylists, hasLength(1));
      expect(restored.userPlaylists.single.title, 'Road Trip');
      expect(restored.userPlaylists.single.tracks.single.id, trackB.id);
    });

    test('OfflineDownloadStore rejects tracks without an authorized download source',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('khayaal_unauth_dl_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = OfflineDownloadStore(directoryProvider: () async => tempDir);
      final registry = AudioSourceRegistry(
        sources: [_MockAudioSource(allowDownloads: false)],
        initialSourceId: 'newpipe',
      );

      final err = await store.save(trackA, sourceRegistry: registry);
      expect(err, isNotNull);
      expect(err, contains('no download'));
      expect(await tempDir.list().toList(), isEmpty);
    });
  });
}
