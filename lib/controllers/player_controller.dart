import 'dart:async';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as ja;
import '../core/errors/app_exceptions.dart';
import '../models/playback_error.dart';
import '../models/resolved_audio_url.dart';
import '../models/track.dart';
import '../services/audio/music_audio_handler.dart';
import '../services/audio_sources/audio_source_registry.dart';
import '../services/network_service.dart';
import '../services/related_songs.dart';
import '../services/storage_service.dart';
import '../widgets/offline_files.dart';

enum RepeatModeOption { off, all, one }

/// Coordinates playback state, authorized URL resolution with automatic
/// refresh on expiry/errors, queue management, shuffle/repeat, and volume.
///
/// Record a play only when the engine reports ready and playing.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required MusicAudioHandler audioHandler,
    required AudioSourceRegistry sourceRegistry,
    required StorageService storage,
    required NetworkService networkService,
    OfflineDownloadStore? downloadStore,
  })  : _audioHandler = audioHandler,
        _sourceRegistry = sourceRegistry,
        _storage = storage,
        _networkService = networkService,
        _downloadStore = downloadStore ?? offlineDownloads {
    _volume = _storage.loadVolume();
    _shuffleEnabled = _storage.loadShuffle();
    _repeatMode = RepeatModeOption.values[_storage.loadRepeatModeIndex()];
    _bindHandler();
  }

  final MusicAudioHandler _audioHandler;
  final AudioSourceRegistry _sourceRegistry;
  final StorageService _storage;
  final NetworkService _networkService;
  final OfflineDownloadStore _downloadStore;
  final Random _random = Random();

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _bufferedSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<ja.PlayerState>? _stateSub;

  final List<Track> _queue = [];
  int _currentIndex = -1;
  bool _isResolvingUrl = false;
  bool _isPlaying = false;
  bool _isBuffering = false;
  Duration _position = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 1.0;
  bool _shuffleEnabled = false;
  RepeatModeOption _repeatMode = RepeatModeOption.off;
  PlaybackError? _lastError;
  String? _statusMessage;
  void Function(Track)? onStarted;
  int _recorded = -1;
  int _cacheSession = -1;
  int _loadSessionId = 0;

  void _recordIfReady() {
    final track = currentTrack;
    if (onStarted == null || track == null || _recorded == _loadSessionId || _isResolvingUrl ||
        !_audioHandler.isPlaying ||
        _audioHandler.player.processingState != ja.ProcessingState.ready) return;
    _recorded = _loadSessionId;
    onStarted?.call(track);
    if (_cacheSession == _loadSessionId && RecentAudioCache.eligible(duration)) {
      unawaited(recentAudio.remember(track, _downloadStore,
          resolve: _sourceRegistry.resolveDownloadUrl));
    }
  }
  DateTime _lastPositionNotify = DateTime.fromMillisecondsSinceEpoch(0);
  ResolvedAudioUrl? _activeResolvedUrl;

  // Reuse the immutable UI snapshot until queue contents actually change.
  // Position ticks must not allocate another full copy of the queue.
  List<Track> _queueSnapshot = const [];
  List<Track> get queue {
    if (!listEquals(_queueSnapshot, _queue)) {
      _queueSnapshot = List.unmodifiable(_queue);
    }
    return _queueSnapshot;
  }
  int get currentIndex => _currentIndex;
  Track? get currentTrack =>
      _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;
  String? get loadingTrackKey =>
      isLoading ? currentTrack?.uniqueKey : null;
  bool get isPlaying => _isResolvingUrl || _isPlaying;
  bool get isLoading => _isResolvingUrl || _isBuffering;
  String? get loadingLabel {
    if (!isLoading) return null;
    return _isResolvingUrl || _recorded != _loadSessionId
        ? 'Tuning in...' : 'In a moment...';
  }

  bool get isResolvingUrl => _isResolvingUrl;
  Duration get position => _position;
  Duration get bufferedPosition => _bufferedPosition;
  Duration get duration {
    if (_duration > Duration.zero) return _duration;
    return currentTrack?.duration ?? Duration.zero;
  }

  double get volume => _volume;
  bool get shuffleEnabled => _shuffleEnabled;
  RepeatModeOption get repeatMode => _repeatMode;
  PlaybackError? get lastError => _lastError;
  String? get statusMessage => _statusMessage;
  bool get hasTrack => currentTrack != null;
  bool get hasNext =>
      _queue.isNotEmpty &&
      (_currentIndex < _queue.length - 1 ||
          _repeatMode == RepeatModeOption.all ||
          _shuffleEnabled);
  bool get hasPrevious =>
      _queue.isNotEmpty &&
      (_currentIndex > 0 ||
          _repeatMode == RepeatModeOption.all ||
          _position > MusicAudioHandler.skipToPreviousThreshold);
  ResolvedAudioUrl? get activeResolvedUrl => _activeResolvedUrl;

  void _bindHandler() {
    _audioHandler.onSkipToNext = skipToNext;
    _audioHandler.onSkipToPrevious = skipToPrevious;
    _audioHandler.onSkipToQueueIndex = jumpToQueueIndex;
    _audioHandler.onSetRepeatMode = (mode) async {
      final mapped = _fromAudioServiceRepeat(mode);
      if (mapped == _repeatMode) return;
      _repeatMode = mapped;
      await _storage.saveRepeatModeIndex(mapped.index);
      _audioHandler.setRepeatModeState(mode);
      notifyListeners();
    };
    _audioHandler.onSetShuffleMode = (mode) async {
      final enabled = mode != AudioServiceShuffleMode.none;
      if (enabled == _shuffleEnabled) return;
      _shuffleEnabled = enabled;
      await _storage.saveShuffle(enabled);
      _audioHandler.setShuffleModeState(mode);
      notifyListeners();
    };
    _audioHandler.onTrackCompleted = _handleTrackCompleted;
    _audioHandler.onPlaybackError = _handleBackgroundPlaybackError;

    _audioHandler.setPlayerVolume(_volume);
    _audioHandler.setShuffleModeState(
      _shuffleEnabled
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
    );
    _audioHandler.setRepeatModeState(_toAudioServiceRepeat(_repeatMode));

    _positionSub = _audioHandler.positionStream.listen((pos) {
      _position = pos;
      final now = DateTime.now();
      if (now.difference(_lastPositionNotify).inMilliseconds >= 200) {
        _lastPositionNotify = now;
        notifyListeners();
      }
    });

    _bufferedSub = _audioHandler.bufferedPositionStream.listen((buf) {
      _bufferedPosition = buf;
    });

    _durationSub = _audioHandler.durationStream.listen((dur) {
      if (dur != null && dur > Duration.zero) {
        _duration = dur;
        notifyListeners();
      }
    });

    _stateSub = _audioHandler.playerStateStream.listen((state) {
      final buffering =
          state.processingState == ja.ProcessingState.loading ||
          state.processingState == ja.ProcessingState.buffering;
      // Keep pause available while the engine is rebuffering.
      final playing =
          state.playing && state.processingState != ja.ProcessingState.completed;
      if (playing && !buffering) _recordIfReady();
      if (playing != _isPlaying || buffering != _isBuffering) {
        _isPlaying = playing;
        _isBuffering = buffering;
        notifyListeners();
      }
    });
  }

  /// Plays a single track directly, optionally using [contextQueue] for Next/Previous.
  Future<void> playTrack(Track track, {List<Track>? contextQueue}) async {
    if (!track.canStream) {
      _emitError(
        track.isUnsupportedSource
            ? const TrackUnavailableException(
                message:
                    'This saved Internet Archive song is no longer available.',
                details: 'UNSUPPORTED_SOURCE',
              )
            : const ContentRestrictedException(),
        track,
      );
      return;
    }

    if (contextQueue != null && contextQueue.isNotEmpty) {
      final playable = contextQueue.where((t) => t.canStream).toList();
      final idx = playable.indexWhere((t) => t.uniqueKey == track.uniqueKey);
      _startQueueSession(autoFill: RelatedSongs.autoFills(playable));
      _queue
        ..clear()
        ..addAll(playable.isNotEmpty ? playable : [track]);
      _currentIndex = idx >= 0 ? idx : 0;
    } else {
      final existingIdx =
          _queue.indexWhere((t) => t.uniqueKey == track.uniqueKey);
      if (existingIdx >= 0) {
        _currentIndex = existingIdx;
      } else {
        _startQueueSession(autoFill: true);
        _queue
          ..clear()
          ..add(track);
        _currentIndex = 0;
      }
    }

    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    await _loadCurrentTrack(autoSkipOnFailure: contextQueue != null && _queue.length > 1);
  }

  Future<void> playQueue(
    List<Track> tracks, {
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    final playable = tracks.where((t) => t.canStream).toList();
    if (playable.isEmpty) {
      _emitError(
        const ContentRestrictedException(
          details: 'No streamable tracks found in this list.',
        ),
        null,
      );
      return;
    }

    _startQueueSession(
        autoFill: playable.every((t) => t.sourceId == 'offline'));
    _queue
      ..clear()
      ..addAll(playable);

    if (shuffle) {
      _shuffleEnabled = true;
      await _storage.saveShuffle(true);
      _audioHandler.setShuffleModeState(AudioServiceShuffleMode.all);
      _currentIndex = _random.nextInt(_queue.length);
    } else {
      if (_shuffleEnabled) {
        _shuffleEnabled = false;
        await _storage.saveShuffle(false);
        _audioHandler.setShuffleModeState(AudioServiceShuffleMode.none);
      }
      _currentIndex = startIndex.clamp(0, _queue.length - 1);
    }

    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    await _loadCurrentTrack(autoSkipOnFailure: _queue.length > 1);
  }

  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    await _loadCurrentTrack(autoSkipOnFailure: _queue.length > 1);
  }

  void addToQueue(Track track) {
    if (!track.canStream) {
      _emitError(
        track.isUnsupportedSource
            ? const TrackUnavailableException(
                message:
                    'This saved Internet Archive song is no longer available.',
                details: 'UNSUPPORTED_SOURCE',
              )
            : const ContentRestrictedException(),
        track,
      );
      return;
    }
    if (_queue.isEmpty) {
      playTrack(track);
      return;
    }
    _queue.add(track);
    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    _statusMessage = 'Added "${track.title}" to queue';
    notifyListeners();
  }

  void playNext(Track track) {
    if (!track.canStream) {
      _emitError(
        track.isUnsupportedSource
            ? const TrackUnavailableException(
                message:
                    'This saved Internet Archive song is no longer available.',
                details: 'UNSUPPORTED_SOURCE',
              )
            : const ContentRestrictedException(),
        track,
      );
      return;
    }
    if (_queue.isEmpty) {
      playTrack(track);
      return;
    }
    final insertAt = (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(insertAt, track);
    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    _statusMessage = 'Will play "${track.title}" next';
    notifyListeners();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final removingCurrent = index == _currentIndex;
    _queue.removeAt(index);

    if (_queue.isEmpty) {
      _loadSessionId++;
      _isResolvingUrl = false;
      _currentIndex = -1;
      _position = Duration.zero;
      _duration = Duration.zero;
      _isPlaying = false;
      _activeResolvedUrl = null;
      await _audioHandler.stop();
      _audioHandler.syncQueueMetadata(_queue, _currentIndex);
      notifyListeners();
      return;
    }

    if (index < _currentIndex) {
      _currentIndex--;
    } else if (removingCurrent) {
      _currentIndex = _currentIndex.clamp(0, _queue.length - 1);
      _audioHandler.syncQueueMetadata(_queue, _currentIndex);
      await _loadCurrentTrack(autoSkipOnFailure: _queue.length > 1);
      return;
    }

    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= _queue.length || oldIndex == newIndex) return;

    final moved = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, moved);

    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex--;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex++;
    }

    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    notifyListeners();
  }

  Future<void> clearQueue({bool keepCurrent = true}) async {
    final current = currentTrack;
    if (keepCurrent && current != null) {
      _queue
        ..clear()
        ..add(current);
      _currentIndex = 0;
      _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    } else {
      _queue.clear();
      _loadSessionId++;
      _isResolvingUrl = false;
      _currentIndex = -1;
      _position = Duration.zero;
      _duration = Duration.zero;
      _isPlaying = false;
      _activeResolvedUrl = null;
      await _audioHandler.stop();
      _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    }
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    final track = currentTrack;
    if (track == null) return;
    if (_isResolvingUrl) {
      _loadSessionId++;
      _isResolvingUrl = false;
      _isBuffering = false;
      _isPlaying = false;
      notifyListeners();
      await _audioHandler.cancelPreparation();
      return;
    }
    if (_audioHandler.isPlaying &&
        _audioHandler.player.processingState != ja.ProcessingState.completed) {
      await _audioHandler.pause();
    } else {
      if (_lastError != null ||
          _audioHandler.player.processingState == ja.ProcessingState.idle ||
          _audioHandler.player.processingState == ja.ProcessingState.completed) {
        await _loadCurrentTrack(
          startPosition:
              _audioHandler.player.processingState == ja.ProcessingState.completed
                  ? Duration.zero
                  : _position,
        );
      } else {
        await _audioHandler.play();
      }
    }
  }

  Future<void> seek(Duration target) async {
    final maxDur = duration;
    final clamped = maxDur > Duration.zero && target > maxDur
        ? maxDur
        : (target < Duration.zero ? Duration.zero : target);
    _position = clamped;
    notifyListeners();
    await _audioHandler.seek(clamped);
  }

  static const _maxAutoAdded = 50;
  String? _relatedSeed;
  int _queueSession = 0;
  int _autoAdded = 0;
  bool _autoFill = true;

  /// Call whenever the listener replaces the queue.
  void _startQueueSession({required bool autoFill}) {
    _queueSession++;
    _autoAdded = 0;
    _autoFill = autoFill;
  }
  final _relatedSongs = RelatedSongs();

  /// Fills Up Next: saved matches first, then related songs from the internet.
  Future<void> _extendQueue() async {
    if (_currentIndex < 0) return;
    final seed = _queue[_currentIndex];
    final session = _queueSession;
    final request = '$session ${seed.uniqueKey}';
    if (_relatedSeed == request) return;
    _relatedSeed = request;
    // The listener may have started a different queue while we waited.
    bool stale() =>
        session != _queueSession ||
        !_queue.any((t) => t.uniqueKey == seed.uniqueKey);
    try {
      await _downloadStore.ready;
      final downloads = Map<String, Track>.of(_downloadStore.saved);
      final offline = seed.sourceId == 'offline';
      var seedKey = seed.uniqueKey;
      if (offline) {
        for (final entry in downloads.entries) {
          if (entry.value.id == seed.id) seedKey = entry.key;
        }
      }

      // A download keeps its YouTube ID, which is needed to ask for more.
      Track? online = seed.isYouTube ? seed : null;
      if (offline && seedKey.startsWith('newpipe:')) {
        online = seed.copyWith(
            id: seedKey.substring('newpipe:'.length), sourceId: 'newpipe');
      }
      bool wantsSongs() =>
          _autoFill &&
          _autoAdded < _maxAutoAdded &&
          _repeatMode == RepeatModeOption.off &&
          (offline || _queue.length - 1 - _currentIndex < 2);
      // Fetch only to fill the queue, or to save a list we do not have yet.
      final known = (await _relatedSongs.load()).containsKey(seedKey);
      var fetched = <Track>[];
      final connected = await _networkService.checkOnline();
      if (online != null && connected && (!known || wantsSongs())) {
        try {
          fetched = await _sourceRegistry.getRelatedTracks(online);
          await _relatedSongs.save(seedKey, fetched);
        } catch (e) {
          debugPrint('Related songs unavailable: $e');
        }
      }
      if (stale() || !wantsSongs()) return;

      final related = await _relatedSongs.load();
      int score(MapEntry<String, Track> e) =>
          RelatedSongs.score(seed, seedKey, e.value, e.key, related);
      var added = 0;
      void add(Track track) {
        if (!track.canStream && track.sourceId != 'offline') return;
        if (_autoAdded >= _maxAutoAdded) return;
        if (_queue.any((t) => RelatedSongs.sameSong(t, track))) return;
        _queue.add(track);
        added++;
        _autoAdded++;
      }

      if (stale()) return;
      final saved = downloads.entries.toList()
        ..sort((a, b) => score(b).compareTo(score(a)));
      if (offline) {
        // Every download goes in; online songs only top up a short library.
        for (final entry in saved) {
          add(entry.value);
        }
        var missing = 10 - _queue.length;
        for (final track in fetched) {
          if (missing <= 0) break;
          final before = added;
          add(track);
          if (added > before) missing--;
        }
      } else {
        final local = <String, Track>{
          if (connected)
            for (final t in _storage.loadRecent())
              if (t.isYouTube) t.uniqueKey: t,
          ...downloads,
        };
        final matches = local.entries.where((e) => score(e) > 0).toList()
          ..sort((a, b) => score(b).compareTo(score(a)));
        for (final entry in matches) {
          if (added >= 5) break;
          add(entry.value);
        }
        for (final track in fetched) {
          if (added >= 10) break;
          add(track);
        }
      }
      if (added > 0) {
        _audioHandler.syncQueueMetadata(_queue, _currentIndex);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Up Next not filled: $e');
    } finally {
      if (_relatedSeed == request) _relatedSeed = null;
    }
  }

  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;

    int nextIndex;
    if (_shuffleEnabled && _queue.length > 1) {
      do {
        nextIndex = _random.nextInt(_queue.length);
      } while (nextIndex == _currentIndex);
    } else if (_currentIndex < _queue.length - 1) {
      nextIndex = _currentIndex + 1;
    } else if (_repeatMode == RepeatModeOption.all) {
      nextIndex = 0;
    } else {
      await _audioHandler.pause();
      await seek(Duration.zero);
      return;
    }

    _currentIndex = nextIndex;
    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    await _loadCurrentTrack(autoSkipOnFailure: _queue.length > 1);
  }

  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;
    if (_position > MusicAudioHandler.skipToPreviousThreshold) {
      await seek(Duration.zero);
      return;
    }

    int prevIndex;
    if (_currentIndex > 0) {
      prevIndex = _currentIndex - 1;
    } else if (_repeatMode == RepeatModeOption.all) {
      prevIndex = _queue.length - 1;
    } else {
      await seek(Duration.zero);
      return;
    }

    _currentIndex = prevIndex;
    _audioHandler.syncQueueMetadata(_queue, _currentIndex);
    await _loadCurrentTrack(autoSkipOnFailure: _queue.length > 1);
  }

  Future<void> toggleShuffle() async {
    _shuffleEnabled = !_shuffleEnabled;
    await _storage.saveShuffle(_shuffleEnabled);
    _audioHandler.setShuffleModeState(
      _shuffleEnabled
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
    );
    notifyListeners();
  }

  Future<void> cycleRepeatMode() async {
    final nextIdx = (_repeatMode.index + 1) % RepeatModeOption.values.length;
    _repeatMode = RepeatModeOption.values[nextIdx];
    await _storage.saveRepeatModeIndex(nextIdx);
    _audioHandler.setRepeatModeState(_toAudioServiceRepeat(_repeatMode));
    notifyListeners();
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    await _audioHandler.setPlayerVolume(_volume);
    await _storage.saveVolume(_volume);
    notifyListeners();
  }

  Future<void> retryCurrentTrack() async {
    if (currentTrack == null) return;
    await _loadCurrentTrack(
      forceRefreshUrl: true,
      startPosition: _position,
    );
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  void consumeStatusMessage() {
    _statusMessage = null;
  }

  Future<void> _handleTrackCompleted() async {
    if (_queue.isEmpty) return;
    if (_repeatMode == RepeatModeOption.one) {
      await seek(Duration.zero);
      await _audioHandler.play();
      return;
    }
    if (_shuffleEnabled && _queue.length > 1) {
      await skipToNext();
      return;
    }
    if (_currentIndex < _queue.length - 1) {
      await skipToNext();
      return;
    }
    if (_repeatMode == RepeatModeOption.all) {
      _currentIndex = 0;
      _audioHandler.syncQueueMetadata(_queue, _currentIndex);
      await _loadCurrentTrack(autoSkipOnFailure: _queue.length > 1);
    } else {
      _isPlaying = false;
      notifyListeners();
    }
  }

  /// Resolves an authorized stream URL, tries mirrors on failure, refreshes
  /// once automatically if an expiring URL fails, and skips unavailable tracks
  /// when playing a multi-track queue.
  Future<void> _loadCurrentTrack({
    bool forceRefreshUrl = false,
    Duration startPosition = Duration.zero,
    bool autoSkipOnFailure = false,
    int skippedCount = 0,
  }) async {
    unawaited(_extendQueue());
    final track = currentTrack;
    if (track == null) return;

    final session = ++_loadSessionId;
    _lastError = null;
    _isPlaying = false;
    _isResolvingUrl = true;
    _position = startPosition;
    _duration = track.duration;
    _bufferedPosition = Duration.zero;
    notifyListeners();

    try {
      await _audioHandler.cancelPreparation();
    } catch (e) {
      if (session == _loadSessionId) _emitError(mapToAppException(e), track);
      return;
    }
    if (session != _loadSessionId) return;
    final saved = track.sourceId == 'offline';
    final device = track.sourceId == 'device';
    Track? localCopy;
    if (!device) {
      localCopy = await _downloadStore.findCompleteLocalTrack(track);
      if (session != _loadSessionId) return;
    }
    if (localCopy == null && !saved && !device) {
      _cacheSession = session;
      final cached = await recentAudio.replay(track);
      if (session != _loadSessionId) return;
      if (cached != null) {
        try {
          await _audioHandler.loadAndPlay(track: track, streamUrl: cached.toString(),
              startPosition: startPosition);
          if (session != _loadSessionId) return;
          _activeResolvedUrl = null;
          _isResolvingUrl = false;
          _recordIfReady();
          notifyListeners();
          return;
        } catch (_) {
          await recentAudio.discard(track).catchError((Object _) {});
          if (session != _loadSessionId) return;
        }
      }
    }
    final local = localCopy != null || saved || device;
    final isOnline = local || await _networkService.checkOnline()
        .timeout(const Duration(seconds: 12), onTimeout: () => false);
    if (session != _loadSessionId) return;
    if (!isOnline) {
      _isResolvingUrl = false;
      _emitError(const NoInternetException(), track);
      return;
    }

    try {
      if (localCopy != null) {
        final localUri = Uri.tryParse(localCopy.id);
        if (localUri?.scheme != 'file') {
          throw const PlaybackException('Invalid local audio file.');
        }
        await _audioHandler.loadAndPlay(
          track: track,
          streamUrl: localCopy.id,
          startPosition: startPosition,
        );
        if (session != _loadSessionId) return;
        _activeResolvedUrl = null;
        _isResolvingUrl = false;
        _recordIfReady();
        notifyListeners();
        return;
      }
      if (saved || device) {
        if (Uri.tryParse(track.id)?.scheme != (saved ? 'file' : 'content')) {
          throw const PlaybackException('Invalid local audio file.');
        }
        await _audioHandler.loadAndPlay(track: track, streamUrl: track.id,
          startPosition: startPosition);
        if (session != _loadSessionId) return;
        _activeResolvedUrl = null;
        _isResolvingUrl = false;
        _recordIfReady();
        notifyListeners();
        return;
      }
      // Always resolve a fresh audio-only stream URL immediately before playing.
      var resolved = await _sourceRegistry.resolveStreamUrl(
        track,
        forceRefresh: true,
      );
      if (session != _loadSessionId) return;

      var played = await _tryPlayCandidates(
        track: track,
        resolved: resolved,
        session: session,
        startPosition: startPosition,
      );

      // Retry once with a freshly resolved audio-only URL if playback fails.
      if (!played && !forceRefreshUrl && session == _loadSessionId) {
        _sourceRegistry.invalidateUrl(track.uniqueKey);
        resolved = await _sourceRegistry.resolveStreamUrl(
          track,
          forceRefresh: true,
        );
        if (session != _loadSessionId) return;
        played = await _tryPlayCandidates(
          track: track,
          resolved: resolved,
          session: session,
          startPosition: startPosition,
        );
      }

      if (session != _loadSessionId) return;

      if (played) {
        _activeResolvedUrl = resolved;
        _isResolvingUrl = false;
        _recordIfReady();
        notifyListeners();
        return;
      }

      throw const PlaybackException(
        'Could not play this track right now. The stream may be expired or unavailable.',
      );
    } catch (e) {
      if (session != _loadSessionId) return;
      final mapped = mapToAppException(e);

      // Do not play anything else if no valid audio-only stream exists.
      if (mapped is NoAudioStreamException) {
        _isResolvingUrl = false;
        _isPlaying = false;
        _activeResolvedUrl = null;
        await _audioHandler.stop();
        _emitError(mapped, track);
        return;
      }

      // Skip unavailable tracks automatically when advancing through a queue.
      final canAutoSkip = autoSkipOnFailure &&
          mapped is! NoInternetException &&
          skippedCount < _queue.length - 1 &&
          _currentIndex < _queue.length - 1;
      if (canAutoSkip) {
        _statusMessage = 'Skipped unavailable track "${track.title}"';
        _currentIndex++;
        _audioHandler.syncQueueMetadata(_queue, _currentIndex);
        await _loadCurrentTrack(
          autoSkipOnFailure: true,
          skippedCount: skippedCount + 1,
        );
        return;
      }

      _isResolvingUrl = false;
      _emitError(mapped, track);
    }
  }

  Future<bool> _tryPlayCandidates({
    required Track track,
    required ResolvedAudioUrl resolved,
    required int session,
    required Duration startPosition,
  }) async {
    final candidates = resolved.candidates;
    for (final url in candidates) {
      if (session != _loadSessionId) return false;
      try {
        await _audioHandler.loadAndPlay(
          track: track,
          streamUrl: url,
          headers: resolved.headers,
          startPosition: startPosition,
        );
        return true;
      } catch (e) {
        final mapped = mapToAppException(e);
        if (mapped is UnsupportedFormatException) {
          rethrow;
        }
      }
    }
    return false;
  }

  void _handleBackgroundPlaybackError(Object error) {
    final track = currentTrack;
    final mapped = mapToAppException(error);
    if (mapped is ExpiredUrlException && track != null) {
      _loadCurrentTrack(
        forceRefreshUrl: true,
        startPosition: _position,
      );
      return;
    }
    _isPlaying = false;
    _emitError(mapped, track);
  }

  void _emitError(AppException exception, Track? track) {
    _isResolvingUrl = false;
    _isBuffering = false;
    _lastError = PlaybackError(
      message: exception.userMessage,
      trackTitle: track?.title,
      canRetry: exception.canRetry,
      timestamp: DateTime.now(),
    );
    notifyListeners();
  }

  AudioServiceRepeatMode _toAudioServiceRepeat(RepeatModeOption mode) {
    switch (mode) {
      case RepeatModeOption.off:
        return AudioServiceRepeatMode.none;
      case RepeatModeOption.all:
        return AudioServiceRepeatMode.all;
      case RepeatModeOption.one:
        return AudioServiceRepeatMode.one;
    }
  }

  RepeatModeOption _fromAudioServiceRepeat(AudioServiceRepeatMode mode) {
    switch (mode) {
      case AudioServiceRepeatMode.none:
        return RepeatModeOption.off;
      case AudioServiceRepeatMode.one:
        return RepeatModeOption.one;
      case AudioServiceRepeatMode.all:
      case AudioServiceRepeatMode.group:
        return RepeatModeOption.all;
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _bufferedSub?.cancel();
    _durationSub?.cancel();
    _stateSub?.cancel();
    super.dispose();
  }
}
