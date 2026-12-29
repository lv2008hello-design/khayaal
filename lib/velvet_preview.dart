import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'controllers/app_scope.dart';
import 'controllers/home_controller.dart';
import 'controllers/library_controller.dart';
import 'controllers/player_controller.dart';
import 'controllers/search_controller.dart';
import 'core/theme/app_theme.dart';
import 'models/artist.dart';
import 'models/music_collection.dart';
import 'models/playback_error.dart';
import 'models/resolved_audio_url.dart';
import 'models/track.dart';
import 'screens/main_shell.dart';
import 'services/audio_sources/audio_source.dart';
import 'services/audio_sources/audio_source_registry.dart';
import 'services/network_service.dart';
import 'services/storage_service.dart';
import 'widgets/offline_files.dart';

/// Standalone Chrome-only UI demo. No production audio source, audio service,
/// network music requests, or persistent library changes.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    throw UnsupportedError('Run this UI demo in Chrome only.');
  }
  final storage = _PreviewStorage(await SharedPreferences.getInstance());
  final network = _PreviewNetwork();
  final registry = AudioSourceRegistry(sources: [_PreviewSource()], initialSourceId: 'preview');
  final library = LibraryController(storage, demo: true);
  final player = _PreviewPlayer();
  player.onStarted = library.rememberPlay;
  for (final track in _tracks.take(6).toList().reversed) {
    await library.rememberPlay(track);
  }
  final home = HomeController(
    sourceRegistry: registry,
    networkService: network,
    libraryController: library,
  );
  final search = MusicSearchController(
    sourceRegistry: registry,
    networkService: network,
  );
  // Only the standalone web preview has sample library content.
  for (final index in [0, 2, 3, 4, 5]) {
    await library.toggleLike(_tracks[index]);
  }
  for (final entry in const [
    ('Midnight Drives', 'A late-night mix for quieter thoughts.', [1, 0, 2, 3]),
    ('Rainy Days', 'Soft songs for rainy afternoons.', [0, 4, 5]),
    ('Slow Sundays', 'A little time to slow down.', [4, 6, 1]),
    ('On Repeat', 'Songs to come back to.', [3, 2, 5]),
  ]) {
    final playlist = await library.createPlaylist(name: entry.$1, description: entry.$2);
    for (final index in entry.$3) {
      await library.addTrackToPlaylist(playlist.id, _tracks[index]);
    }
  }
  // Fictional metadata only; this does not save or fetch audio files.
  offlineDownloads.demo.addEntries(_tracks.take(6).map((track) =>
    MapEntry(track.uniqueKey, track)));
  await offlineDownloads.ready;

  runApp(AppScope(
    sourceRegistry: registry,
    networkService: network,
    library: library,
    player: player,
    home: home,
    search: search,
    child: MaterialApp(
      title: 'Khayaal • UI preview',
      theme: AppTheme.darkTheme,
      debugShowCheckedModeBanner: false,
      home: const MainShell(),
      builder: (context, child) => ColoredBox(
        color: const Color(0xFF080709),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Material(
              color: AppTheme.background,
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    color: AppTheme.surfaceElevated,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: const Text(
                      'UI PREVIEW · SAMPLE DATA · NO AUDIO',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.primarySoft,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          size: Size(constraints.maxWidth, constraints.maxHeight),
                        ),
                        child: ClipRect(child: child!),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  ));
}

// Fictional titles, artists and metadata; no external music or artwork.
const _tracks = <Track>[
  Track(id: 'demo-1', artworkUrl: 'demo:1', sourceId: 'preview', title: 'Rose After Rain',
      artistName: 'Arden Vale', duration: Duration(minutes: 3, seconds: 42), genre: 'Pop'),
  Track(id: 'demo-2', artworkUrl: 'demo:2', sourceId: 'preview', title: 'City at Dusk',
      artistName: 'Mira North', duration: Duration(minutes: 4, seconds: 8), genre: 'Chill'),
  Track(id: 'demo-3', artworkUrl: 'demo:3', sourceId: 'preview', title: 'Glass Horizon',
      artistName: 'The Quiet Hours', duration: Duration(minutes: 3, seconds: 17), genre: 'Lo-Fi'),
  Track(id: 'demo-4', artworkUrl: 'demo:4', sourceId: 'preview', title: 'Moonlit Avenue',
      artistName: 'Arden Vale', duration: Duration(minutes: 3, seconds: 58), genre: 'Electronic'),
  Track(id: 'demo-5', artworkUrl: 'demo:5', sourceId: 'preview', title: 'Soft Landing',
      artistName: 'June Harbor', duration: Duration(minutes: 2, seconds: 56), genre: 'Acoustic'),
  Track(id: 'demo-6', artworkUrl: 'demo:6', sourceId: 'preview', title: 'Night Orchard',
      artistName: 'Mira North', duration: Duration(minutes: 4, seconds: 12), genre: 'Jazz'),
  Track(id: 'demo-7', artworkUrl: 'demo:7', sourceId: 'preview', title: 'Slow Motion Sky',
      artistName: 'June Harbor', duration: Duration(minutes: 3, seconds: 31), genre: 'Rock'),
];

class _PreviewNetwork extends NetworkService {
  @override
  Future<bool> checkOnline() async => true;
}

class _PreviewStorage extends StorageService {
  _PreviewStorage(SharedPreferences prefs) : super(prefs);
  @override
  List<Track> loadLikedTracks() => [];
  @override
  List<MusicCollection> loadUserPlaylists() => [];
  @override
  List<MusicCollection> loadSavedAlbums() => [];
  @override
  String? loadPreferredGenre() => null;
  @override
  String? loadSelectedSourceId() => null;
  @override
  double loadVolume() => 0.7;
  @override
  bool loadShuffle() => false;
  @override
  int loadRepeatModeIndex() => 0;
  @override
  Future<void> saveLikedTracks(List<Track> tracks) async {}
  @override
  Future<void> saveUserPlaylists(List<MusicCollection> playlists) async {}
  @override
  Future<void> saveSavedAlbums(List<MusicCollection> albums) async {}
  @override
  Future<void> savePreferredGenre(String? genre) async {}
  @override
  Future<void> saveSelectedSourceId(String? sourceId) async {}
  @override
  Future<void> saveVolume(double volume) async {}
  @override
  Future<void> saveShuffle(bool enabled) async {}
  @override
  Future<void> saveRepeatModeIndex(int index) async {}
}

class _PreviewSource implements AudioSource {
  @override
  String get id => 'preview';
  @override
  String get displayName => 'Preview catalog';
  @override
  String get description => 'Fictional demo tracks for inspecting the interface.';
  @override
  String get authorizationNote => 'UI demo only; no music is streamed.';
  @override
  bool get isEnabled => true;
  @override
  bool get isConfigured => true;
  @override
  bool get supportsBrowseFeeds => true;
  @override
  bool get supportsDownloads => false;

  @override
  Future<ResolvedAudioUrl> resolveDownloadUrl(Track track) async =>
      throw UnsupportedError('No audio download is available in the UI preview.');

  @override
  Future<List<Track>> getPopularTracks({int limit = 20}) async =>
      _tracks.take(limit).toList();
  @override
  Future<List<Track>> getRecommendedTracks({String? genre, int limit = 20}) async =>
      _tracks.reversed.take(limit).toList();
  @override
  Future<List<MusicCollection>> getFeaturedPlaylists({int limit = 15}) async =>
      <MusicCollection>[
        MusicCollection(id: 'mix-1', sourceId: id, title: 'After hours', artworkUrl: 'demo:3',
            description: 'Sample playlist', tracks: _tracks.take(4).toList()),
        MusicCollection(id: 'mix-2', sourceId: id, title: 'Quiet mornings', artworkUrl: 'demo:6',
            description: 'Sample playlist', tracks: _tracks.skip(3).toList()),
      ].take(limit).toList();
  @override
  Future<List<Track>> getCollectionTracks(String collectionId, {int limit = 50}) async =>
      _tracks.take(limit).toList();
  @override
  Future<List<Track>> getArtistTracks(String artistId, {int limit = 40}) async =>
      _tracks.take(limit).toList();
  @override
  Future<List<Track>> searchTracks(String query, {int limit = 7}) async {
    final q = query.toLowerCase().trim();
    final words = q.split(RegExp(r'\s+'));
    final matches = _tracks.where((t) => words.any((w) =>
        w.isNotEmpty &&
        '${t.title} ${t.artistName} ${t.genre}'.toLowerCase().contains(w)));
    return (q == 'demo' ? _tracks : matches).take(limit).toList();
  }
  @override
  Future<SourceSearchResult> search(String query, {int limit = 7}) async =>
      SourceSearchResult(tracks: await searchTracks(query, limit: limit), sourceId: id);
  @override
  Future<List<Artist>> searchArtists(String query, {int limit = 15}) async => [];
  @override
  Future<List<MusicCollection>> searchCollections(String query, {int limit = 15}) async => [];
  @override
  Future<ResolvedAudioUrl> resolveStreamUrl(Track track) async =>
      throw UnsupportedError('No audio is available in the UI preview.');
}

/// Implements the existing controller interface with local simulated state.
class _PreviewPlayer extends ChangeNotifier implements PlayerController {
  _PreviewPlayer() : _queue = List.of(_tracks) {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_playing) return;
      if (_position >= duration) {
        if (_repeat == RepeatModeOption.one) {
          _position = Duration.zero;
          notifyListeners();
        } else {
          unawaited(skipToNext());
        }
      } else {
        _position += const Duration(seconds: 1);
        notifyListeners();
      }
    });
  }

  @override
  void Function(Track)? onStarted;
  final List<Track> _queue;
  late final Timer _timer;
  int _index = 0;
  bool _playing = false;
  bool _shuffle = false;
  RepeatModeOption _repeat = RepeatModeOption.off;
  Duration _position = const Duration(seconds: 58);
  double _volume = 0.7;

  @override
  List<Track> get queue => List.unmodifiable(_queue);
  @override
  int get currentIndex => _index;
  @override
  Track? get currentTrack => _index >= 0 && _index < _queue.length ? _queue[_index] : null;
  @override
  String? get loadingTrackKey => null;
  @override
  bool get isPlaying => _playing;
  @override
  bool get isLoading => false;
  @override
  String? get loadingLabel => null;
  @override
  bool get isResolvingUrl => false;
  @override
  Duration get position => _position;
  @override
  Duration get bufferedPosition => duration;
  @override
  Duration get duration => currentTrack?.duration ?? Duration.zero;
  @override
  double get volume => _volume;
  @override
  bool get shuffleEnabled => _shuffle;
  @override
  RepeatModeOption get repeatMode => _repeat;
  @override
  PlaybackError? get lastError => null;
  @override
  String? get statusMessage => null;
  @override
  bool get hasTrack => currentTrack != null;
  @override
  bool get hasNext => _queue.isNotEmpty && (_index < _queue.length - 1 || _repeat == RepeatModeOption.all);
  @override
  bool get hasPrevious => _index > 0 || _position > const Duration(seconds: 3);
  @override
  ResolvedAudioUrl? get activeResolvedUrl => null;

  @override
  Future<void> playTrack(Track track, {List<Track>? contextQueue}) async {
    final entries = contextQueue?.toList() ??
        (_queue.any((t) => t.uniqueKey == track.uniqueKey)
            ? _queue.toList()
            : [track]);
    if (!entries.any((t) => t.uniqueKey == track.uniqueKey)) entries.add(track);
    _queue..clear()..addAll(entries);
    await jumpToQueueIndex(_queue.indexWhere((t) => t.uniqueKey == track.uniqueKey));
  }
  @override
  Future<void> playQueue(List<Track> tracks, {int startIndex = 0, bool shuffle = false}) async {
    if (tracks.isEmpty) return;
    final entries = tracks.toList();
    if (shuffle) entries.shuffle();
    _shuffle = shuffle;
    _queue..clear()..addAll(entries);
    await jumpToQueueIndex(shuffle ? 0 : startIndex.clamp(0, _queue.length - 1).toInt());
  }
  @override
  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _index = index;
    _position = Duration.zero;
    _playing = true;
    onStarted?.call(_queue[index]);
    notifyListeners();
  }
  @override
  void addToQueue(Track track) {
    _queue.add(track);
    if (_index < 0) _index = 0;
    notifyListeners();
  }
  @override
  void playNext(Track track) {
    _queue.insert((_index + 1).clamp(0, _queue.length).toInt(), track);
    if (_index < 0) _index = 0;
    notifyListeners();
  }
  @override
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    if (_queue.isEmpty) {
      _index = -1;
      _playing = false;
      _position = Duration.zero;
    } else if (index < _index) {
      _index--;
    } else if (index == _index) {
      _index = _index.clamp(0, _queue.length - 1).toInt();
      _position = Duration.zero;
    }
    notifyListeners();
  }
  @override
  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    final current = currentTrack;
    if (newIndex > oldIndex) newIndex--;
    final moved = _queue.removeAt(oldIndex);
    _queue.insert(newIndex.clamp(0, _queue.length).toInt(), moved);
    _index = current == null ? -1 : _queue.indexOf(current);
    notifyListeners();
  }
  @override
  Future<void> clearQueue({bool keepCurrent = true}) async {
    final current = currentTrack;
    _queue.clear();
    if (keepCurrent && current != null) {
      _queue.add(current);
      _index = 0;
    } else {
      _index = -1;
      _playing = false;
      _position = Duration.zero;
    }
    notifyListeners();
  }
  @override
  Future<void> togglePlayPause() async {
    if (currentTrack == null) return;
    _playing = !_playing;
    if (_playing) onStarted?.call(currentTrack!);
    notifyListeners();
  }
  @override
  Future<void> seek(Duration target) async {
    _position = Duration(milliseconds: target.inMilliseconds.clamp(0, duration.inMilliseconds).toInt());
    notifyListeners();
  }
  @override
  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;
    if (_index < _queue.length - 1) {
      await jumpToQueueIndex(_index + 1);
    } else if (_repeat == RepeatModeOption.all) {
      await jumpToQueueIndex(0);
    } else {
      _playing = false;
      _position = Duration.zero;
      notifyListeners();
    }
  }
  @override
  Future<void> skipToPrevious() async {
    if (_index > 0) {
      await jumpToQueueIndex(_index - 1);
    } else {
      await seek(Duration.zero);
    }
  }
  @override
  Future<void> toggleShuffle() async {
    _shuffle = !_shuffle;
    notifyListeners();
  }
  @override
  Future<void> cycleRepeatMode() async {
    _repeat = RepeatModeOption.values[(_repeat.index + 1) % RepeatModeOption.values.length];
    notifyListeners();
  }
  @override
  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0).toDouble();
    notifyListeners();
  }
  @override
  Future<void> retryCurrentTrack() async {}
  @override
  void clearError() {}
  @override
  void consumeStatusMessage() {}
  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
