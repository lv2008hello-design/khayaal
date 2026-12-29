import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' as ja;
import '../../models/track.dart';

/// Background audio handler integrating [just_audio] (AndroidX Media3 1.4.1),
/// [audio_service], and [audio_session] for lock-screen controls, notifications,
/// Bluetooth/headset buttons, interruption handling, and queue playback.
///
/// Architectural notes adapted from NewPipe's `PlayerService`, `Player.java`,
/// and `MediaSessionPlayerUi`:
/// - Single foreground `MediaBrowserServiceCompat` instance (via `audio_service`).
/// - 5-second skip-to-previous restart threshold (`PLAY_PREV_ACTIVATION_LIMIT_MILLIS`).
/// - Full MediaSession command wiring (`skipToQueueItem`, `setRepeatMode`, `setShuffleMode`).
/// - Explicit pre-duck volume capture so ducking restores cleanly without drift.
/// - Supports both HTTPS authorized streams and local `file://` audio paths.
class MusicAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  MusicAudioHandler() {
    _init();
  }

  static const Duration skipToPreviousThreshold = Duration(seconds: 5);
  static const bool useProxyForRequestHeaders = false;
  static const MethodChannel _audioEffectsChannel =
      MethodChannel('com.example.music_app/audio_effects');

  // Pass request headers directly to Media3/ExoPlayer over HTTPS instead of
  // routing through just_audio's cleartext localhost HTTP proxy, which is
  // blocked by android:usesCleartextTraffic="false" in AndroidManifest.xml.
  final ja.AudioPlayer _player = ja.AudioPlayer(
    useProxyForRequestHeaders: useProxyForRequestHeaders,
  );
  AudioSession? _audioSession;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<ja.PlaybackEvent>? _playbackEventSub;
  StreamSubscription<ja.PlayerState>? _playerStateSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<int?>? _audioSessionIdSub;
  int? _lastAudioSessionId;

  bool _resumeAfterInterruption = false;
  bool _completionGuard = false;
  int _generation = 0;

  // just_audio's play future lasts until playback is interrupted or ends.
  void _startPlayback(int generation) {
    if (generation != _generation) return;
    unawaited(_player.play().catchError((Object error, StackTrace stack) {
      if (generation == _generation) onPlaybackError?.call(error);
    }));
  }

  Future<void> cancelPreparation() async {
    _generation++;
    _resumeAfterInterruption = false;
    await _player.stop();
  }
  double? _preDuckVolume;

  /// Hooked by PlayerController so notification / headset / MediaSession commands
  /// stay synchronized with Velvet's queue and state.
  Future<void> Function()? onSkipToNext;
  Future<void> Function()? onSkipToPrevious;
  Future<void> Function(int index)? onSkipToQueueIndex;
  Future<void> Function(AudioServiceRepeatMode mode)? onSetRepeatMode;
  Future<void> Function(AudioServiceShuffleMode mode)? onSetShuffleMode;
  Future<void> Function()? onTrackCompleted;
  void Function(Object error)? onPlaybackError;

  ja.AudioPlayer get player => _player;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration> get bufferedPositionStream => _player.bufferedPositionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<ja.PlayerState> get playerStateStream => _player.playerStateStream;
  Duration get currentPosition => _player.position;
  Duration get currentDuration => _player.duration ?? Duration.zero;
  double get currentVolume => _player.volume;
  bool get isPlaying => _player.playing;

  Future<void> _init() async {
    final session = await AudioSession.instance;
    _audioSession = session;
    await session.configure(const AudioSessionConfiguration.music());

    // Handle phone calls, alarms, assistant prompts, and navigation audio.
    _interruptionSub = session.interruptionEventStream.listen((event) {
      if (event.begin) {
        switch (event.type) {
          case AudioInterruptionType.duck:
            _preDuckVolume ??= _player.volume;
            _player.setVolume((_preDuckVolume! * 0.35).clamp(0.05, 1.0));
            break;
          case AudioInterruptionType.pause:
          case AudioInterruptionType.unknown:
            if (_player.playing) {
              _resumeAfterInterruption = true;
              pause();
            }
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            final restore = _preDuckVolume;
            _preDuckVolume = null;
            if (restore != null) {
              _player.setVolume(restore.clamp(0.0, 1.0));
            }
            break;
          case AudioInterruptionType.pause:
            if (_resumeAfterInterruption) {
              _resumeAfterInterruption = false;
              play();
            }
            break;
          case AudioInterruptionType.unknown:
            _resumeAfterInterruption = false;
            break;
        }
      }
    });

    // Pause automatically when headphones or Bluetooth audio disconnect.
    _noisySub = session.becomingNoisyEventStream.listen((_) {
      pause();
    });

    _playbackEventSub = _player.playbackEventStream.listen(
      _broadcastState,
      onError: (Object error, StackTrace stackTrace) {
        onPlaybackError?.call(error);
      },
    );

    _playerStateSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ja.ProcessingState.completed &&
          !_completionGuard) {
        _completionGuard = true;
        final handler = onTrackCompleted;
        if (handler != null) {
          handler().whenComplete(() {
            _completionGuard = false;
          });
        } else {
          _completionGuard = false;
        }
      }
      _broadcastState(_player.playbackEvent);
    });

    _durationSub = _player.durationStream.listen((duration) {
      final current = mediaItem.value;
      if (current != null && duration != null && duration != current.duration) {
        mediaItem.add(current.copyWith(duration: duration));
      }
    });

    // Adapted from NewPipe's AudioReactor: broadcast Media3 audio session ID
    // to Android equalizer / audio-effect apps.
    if (Platform.isAndroid) {
      _audioSessionIdSub =
          _player.androidAudioSessionIdStream.listen((sessionId) {
        if (sessionId == _lastAudioSessionId) return;
        _lastAudioSessionId = sessionId;
        if (sessionId != null && sessionId > 0) {
          _audioEffectsChannel.invokeMethod<bool>(
            'openSession',
            {'sessionId': sessionId},
          ).catchError((_) => false);
        }
      });
    }
  }

  /// Loads and starts playback of an authorized remote stream URL or local file
  /// path for [track].
  Future<void> loadAndPlay({
    required Track track,
    required String streamUrl,
    Map<String, String> headers = const {},
    Duration startPosition = Duration.zero,
  }) async {
    final generation = ++_generation;
    _completionGuard = false;
    final artUri =
        track.artworkUrl != null ? Uri.tryParse(track.artworkUrl!) : null;
    mediaItem.add(
      MediaItem(
        id: track.uniqueKey,
        title: track.title,
        artist: track.artistName,
        album: track.albumTitle ?? 'Single',
        duration: track.duration > Duration.zero ? track.duration : null,
        artUri: artUri,
        extras: {
          'sourceId': track.sourceId,
          'trackId': track.id,
        },
      ),
    );

    try {
      final audioSource = _buildAudioSource(streamUrl, headers, mediaItem.value);
      await _audioSession?.setActive(true);
      if (generation != _generation) return;
      await _player.setAudioSource(
        audioSource,
        initialPosition: startPosition > Duration.zero ? startPosition : null,
      );
      _startPlayback(generation);
    } catch (e) {
      if (generation != _generation) return;
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.error,
          playing: false,
        ),
      );
      rethrow;
    }
  }

  ja.AudioSource _buildAudioSource(
    String target,
    Map<String, String> headers,
    MediaItem? tag,
  ) {
    final uri = Uri.tryParse(target);
    if (uri != null && uri.scheme == 'file') {
      return ja.AudioSource.file(uri.toFilePath(), tag: tag);
    }
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'content')) {
      return ja.AudioSource.uri(
        uri,
        headers: headers.isNotEmpty ? headers : null,
        tag: tag,
      );
    }
    return ja.AudioSource.file(target, tag: tag);
  }

  void syncQueueMetadata(List<Track> tracks, int currentIndex) {
    queue.add(
      tracks
          .map(
            (t) => MediaItem(
              id: t.uniqueKey,
              title: t.title,
              artist: t.artistName,
              album: t.albumTitle ?? 'Single',
              duration: t.duration > Duration.zero ? t.duration : null,
              artUri: t.artworkUrl != null ? Uri.tryParse(t.artworkUrl!) : null,
            ),
          )
          .toList(),
    );
    playbackState.add(
      playbackState.value.copyWith(
        queueIndex: currentIndex >= 0 && currentIndex < tracks.length
            ? currentIndex
            : null,
      ),
    );
  }

  @override
  Future<void> play() async {
    _resumeAfterInterruption = false;
    final generation = ++_generation;
    await _audioSession?.setActive(true);
    _startPlayback(generation);
  }

  @override
  Future<void> pause() async {
    _generation++;
    await _player.pause();
  }

  @override
  Future<void> stop() async {
    _resumeAfterInterruption = false;
    _preDuckVolume = null;
    await cancelPreparation();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _broadcastState(_player.playbackEvent);
  }

  @override
  Future<void> skipToNext() async {
    if (onSkipToNext != null) {
      await onSkipToNext!();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.position > skipToPreviousThreshold) {
      await seek(Duration.zero);
      return;
    }
    if (onSkipToPrevious != null) {
      await onSkipToPrevious!();
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (onSkipToQueueIndex != null) {
      await onSkipToQueueIndex!(index);
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    if (onSetRepeatMode != null) {
      await onSetRepeatMode!(repeatMode);
    } else {
      setRepeatModeState(repeatMode);
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    if (onSetShuffleMode != null) {
      await onSetShuffleMode!(shuffleMode);
    } else {
      setShuffleModeState(shuffleMode);
    }
  }

  Future<void> setPlayerVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    _preDuckVolume = null;
    await _player.setVolume(clamped);
  }

  void setRepeatModeState(AudioServiceRepeatMode mode) {
    playbackState.add(playbackState.value.copyWith(repeatMode: mode));
  }

  void setShuffleModeState(AudioServiceShuffleMode mode) {
    playbackState.add(playbackState.value.copyWith(shuffleMode: mode));
  }

  void _broadcastState(ja.PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.skipToQueueItem,
          MediaAction.setRepeatMode,
          MediaAction.setShuffleMode,
          MediaAction.playPause,
          MediaAction.stop,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _mapProcessingState(_player.processingState),
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }

  AudioProcessingState _mapProcessingState(ja.ProcessingState state) {
    switch (state) {
      case ja.ProcessingState.idle:
        return AudioProcessingState.idle;
      case ja.ProcessingState.loading:
        return AudioProcessingState.loading;
      case ja.ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ja.ProcessingState.ready:
        return AudioProcessingState.ready;
      case ja.ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  Future<void> disposeResources() async {
    await _interruptionSub?.cancel();
    await _noisySub?.cancel();
    await _playbackEventSub?.cancel();
    await _playerStateSub?.cancel();
    await _durationSub?.cancel();
    await _audioSessionIdSub?.cancel();
    if (Platform.isAndroid && _lastAudioSessionId != null) {
      try {
        await _audioEffectsChannel.invokeMethod<bool>(
          'closeSession',
          {'sessionId': _lastAudioSessionId},
        );
      } catch (_) {}
      _lastAudioSessionId = null;
    }
    await _player.dispose();
  }
}
