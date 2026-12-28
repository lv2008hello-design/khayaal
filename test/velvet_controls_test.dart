import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:music_app/controllers/player_controller.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/audio/music_audio_handler.dart';
import 'package:music_app/services/audio_sources/audio_source_registry.dart';
import 'package:music_app/services/network_service.dart';
import 'package:music_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Handler extends Fake implements MusicAudioHandler {
  final states = StreamController<ja.PlayerState>.broadcast(sync: true);
  final pending = Completer<void>();
  final started = Completer<void>();
  int cancellations = 0;
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration> get bufferedPositionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<ja.PlayerState> get playerStateStream => states.stream;
  @override
  Future<void> cancelPreparation() async { cancellations++; }
  @override
  Future<void> loadAndPlay({required Track track, required String streamUrl,
      Map<String, String> headers = const {}, Duration startPosition = Duration.zero}) {
    started.complete();
    return pending.future;
  }
  @override
  Future<void> setPlayerVolume(double volume) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Pause cancels a pending local load and ignores its late completion', () async {
    SharedPreferences.setMockInitialValues({});
    final handler = _Handler();
    final network = NetworkService();
    final player = PlayerController(audioHandler: handler,
      sourceRegistry: AudioSourceRegistry(sources: []),
      networkService: network, storage: await StorageService.create());
    final load = player.playTrack(const Track(id: 'content://demo/1',
      sourceId: 'device', title: 'Sample', artistName: 'Device'));
    await handler.started.future.timeout(const Duration(seconds: 2));
    expect(player.isLoading, isTrue);
    await player.togglePlayPause();
    expect(handler.cancellations, 2);
    handler.pending.complete();
    await load;
    expect(player.isPlaying, isFalse);
    expect(player.isLoading, isFalse);
    handler.states.add(ja.PlayerState(true, ja.ProcessingState.buffering));
    expect(player.isPlaying, isTrue);
    expect(player.isLoading, isTrue);
    handler.states.add(ja.PlayerState(true, ja.ProcessingState.ready));
    expect(player.isLoading, isFalse);
    player.dispose();
    await handler.states.close();
    await network.dispose();
  });
}
