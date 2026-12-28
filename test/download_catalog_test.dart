import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:music_app/controllers/player_controller.dart';
import 'package:music_app/core/errors/app_exceptions.dart';
import 'package:music_app/models/resolved_audio_url.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/audio/music_audio_handler.dart';
import 'package:music_app/services/audio_sources/audio_source_registry.dart';
import 'package:music_app/services/audio_sources/newpipe_audio_source.dart';
import 'package:music_app/services/network_service.dart';
import 'package:music_app/services/storage_service.dart';
import 'package:music_app/widgets/offline_files.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHeaders extends Fake implements HttpHeaders {
  _FakeHeaders([Map<String, String>? initial]) {
    if (initial != null) {
      initial.forEach((k, v) => _map[k.toLowerCase()] = [v]);
    }
  }

  final Map<String, List<String>> _map = {};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = [value.toString()];
  }

  @override
  String? value(String name) {
    final list = _map[name.toLowerCase()];
    return list == null || list.isEmpty ? null : list.first;
  }

  @override
  ContentType? get contentType {
    final raw = value(HttpHeaders.contentTypeHeader);
    return raw == null ? null : ContentType.parse(raw);
  }
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse({
    required this.statusCode,
    required List<int> body,
    Map<String, String>? headers,
  })  : _body = body,
        headers = _FakeHeaders(headers);

  final List<int> _body;

  @override
  final int statusCode;

  @override
  final HttpHeaders headers;

  @override
  int get contentLength => _body.length;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_body]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Future<E> drain<E>([E? futureValue]) async => futureValue as E;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest extends Fake implements HttpClientRequest {
  _FakeRequest(this.uri, this._handler);

  @override
  final Uri uri;
  final Future<HttpClientResponse> Function(Uri uri, _FakeHeaders headers)
      _handler;

  @override
  bool followRedirects = true;

  @override
  final _FakeHeaders headers = _FakeHeaders();

  @override
  Future<HttpClientResponse> close() => _handler(uri, headers);
}

class _FakeHttpClient extends Fake implements HttpClient {
  _FakeHttpClient(this._handler);

  final Future<HttpClientResponse> Function(Uri uri, _FakeHeaders headers)
      _handler;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeRequest(url, _handler);

  @override
  void close({bool force = false}) {}
}

class _OfflineNetwork extends NetworkService {
  @override
  Future<bool> checkOnline() async => false;
}

class _RecordingAudioHandler extends Fake implements MusicAudioHandler {
  final states = StreamController<ja.PlayerState>.broadcast(sync: true);
  final loadedUrls = <String>[];

  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration> get bufferedPositionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<ja.PlayerState> get playerStateStream => states.stream;
  @override
  ja.AudioPlayer get player => throw UnimplementedError();
  @override
  bool get isPlaying => false;
  @override
  Future<void> cancelPreparation() async {}
  @override
  Future<void> setPlayerVolume(double volume) async {}
  @override
  void setShuffleModeState(dynamic mode) {}
  @override
  void setRepeatModeState(dynamic mode) {}
  @override
  void syncQueueMetadata(List<Track> tracks, int currentIndex) {}
  @override
  Future<void> loadAndPlay({
    required Track track,
    required String streamUrl,
    Map<String, String> headers = const {},
    Duration startPosition = Duration.zero,
  }) async {
    loadedUrls.add(streamUrl);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const track = Track(
    id: 'dQw4w9WgXcQ',
    sourceId: 'newpipe',
    title: 'Test Song',
    artistName: 'Test Artist',
    duration: Duration(seconds: 120),
    sourcePageUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
  );

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('velvet_dl_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('downloadUri still validates explicit HTTPS catalog entries', () {
    const link = 'https://example.invalid/owned.mp3';
    expect(downloadUri(track, catalog: {track.uniqueKey: link}), Uri.parse(link));
    for (final invalid in [
      'file:///tmp/song',
      'http://example.invalid/song',
      'https://name@example.invalid/song',
      'https:///song',
    ]) {
      expect(downloadUri(track, catalog: {track.uniqueKey: invalid}), isNull);
    }
  });

  test('NewPipeAudioSource supports downloads and requests download=true', () async {
    const channel = MethodChannel('com.example.music_app/newpipe_dl_test');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getAudioUrl') {
        return {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fmp4',
          'mimeType': 'audio/mp4',
          'format': 'M4A',
          'bitrate': 128,
          'itag': 140,
          'userAgent': NewPipeAudioSource.defaultUserAgent,
        };
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final source = NewPipeAudioSource(
      channel: channel,
      isAndroidOverride: true,
    );
    expect(source.supportsDownloads, isTrue);

    final resolved = await source.resolveDownloadUrl(track);
    expect(resolved.format, 'M4A');
    expect(resolved.headers['User-Agent'], NewPipeAudioSource.defaultUserAgent);
    expect(calls.single.arguments, {
      'videoUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      'download': true,
    });
  });

  test('NewPipeAudioSource rejects non-M4A/WEBM formats for download', () async {
    const channel = MethodChannel('com.example.music_app/newpipe_dl_reject');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return {
        'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fmpeg',
        'mimeType': 'audio/mpeg',
        'format': 'MP3',
        'bitrate': 128,
      };
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final source = NewPipeAudioSource(
      channel: channel,
      isAndroidOverride: true,
    );
    expect(
      () => source.resolveDownloadUrl(track),
      throwsA(isA<NoAudioStreamException>()),
    );
  });

  test('downloads in HTTP Range chunks with NewPipe User-Agent and saves metadata',
      () async {
    final payload = List<int>.generate(10, (i) => i);
    final seenRanges = <String>[];
    final seenUserAgents = <String>[];

    final store = OfflineDownloadStore(
      directoryProvider: () async => tempDir,
      chunkSize: 4,
      httpClientFactory: () => _FakeHttpClient((uri, headers) async {
        final ua = headers.value('user-agent') ?? '';
        final range = headers.value('range') ?? '';
        seenUserAgents.add(ua);
        seenRanges.add(range);
        final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range)!;
        final start = int.parse(match.group(1)!);
        final end = int.parse(match.group(2)!).clamp(0, payload.length - 1);
        final slice = payload.sublist(start, end + 1);
        return _FakeResponse(
          statusCode: HttpStatus.partialContent,
          body: slice,
          headers: {
            'content-type': 'audio/mp4',
            'content-range': 'bytes $start-$end/${payload.length}',
          },
        );
      }),
    );

    final err = await store.save(
      track,
      resolveDownload: (t) async => ResolvedAudioUrl(
        trackKey: t.uniqueKey,
        sourceId: t.sourceId,
        url: 'https://cdn.example.com/audio.m4a',
        fetchedAt: DateTime.now(),
        expiresAt: DateTime.now(),
        format: 'M4A',
        mimeType: 'audio/mp4',
        headers: const {'User-Agent': NewPipeAudioSource.defaultUserAgent},
      ),
    );

    expect(err, isNull);
    expect(seenRanges, ['bytes=0-3', 'bytes=4-7', 'bytes=8-9']);
    expect(
      seenUserAgents.every((ua) => ua == NewPipeAudioSource.defaultUserAgent),
      isTrue,
    );

    final savedTrack = await store.findCompleteLocalTrack(track);
    expect(savedTrack, isNotNull);
    final savedFile = File.fromUri(Uri.parse(savedTrack!.id));
    expect(await savedFile.readAsBytes(), payload);
  });

  test('blocks non-HTTPS redirect and deletes partial files', () async {
    final store = OfflineDownloadStore(
      directoryProvider: () async => tempDir,
      chunkSize: 4,
      httpClientFactory: () => _FakeHttpClient((uri, headers) async {
        return _FakeResponse(
          statusCode: HttpStatus.found,
          body: const [],
          headers: {'location': 'http://insecure.example.com/audio.m4a'},
        );
      }),
    );

    final err = await store.save(
      track,
      resolveDownload: (t) async => ResolvedAudioUrl(
        trackKey: t.uniqueKey,
        sourceId: t.sourceId,
        url: 'https://cdn.example.com/audio.m4a',
        fetchedAt: DateTime.now(),
        expiresAt: DateTime.now(),
        format: 'M4A',
        mimeType: 'audio/mp4',
      ),
    );

    expect(err, contains('non-HTTPS redirect'));
    final remaining = await tempDir.list().toList();
    expect(remaining, isEmpty);
  });

  test('on 403, refreshes URL once and resumes when format and size match',
      () async {
    final payload = List<int>.generate(8, (i) => i + 10);
    var resolveCount = 0;
    var triggered403 = false;

    final store = OfflineDownloadStore(
      directoryProvider: () async => tempDir,
      chunkSize: 4,
      httpClientFactory: () => _FakeHttpClient((uri, headers) async {
        final range = headers.value('range') ?? '';
        if (range == 'bytes=4-7' && !triggered403) {
          triggered403 = true;
          return _FakeResponse(statusCode: HttpStatus.forbidden, body: const []);
        }
        final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range)!;
        final start = int.parse(match.group(1)!);
        final end = int.parse(match.group(2)!).clamp(0, payload.length - 1);
        return _FakeResponse(
          statusCode: HttpStatus.partialContent,
          body: payload.sublist(start, end + 1),
          headers: {
            'content-type': 'audio/mp4',
            'content-range': 'bytes $start-$end/${payload.length}',
          },
        );
      }),
    );

    final err = await store.save(
      track,
      resolveDownload: (t) async {
        resolveCount++;
        return ResolvedAudioUrl(
          trackKey: t.uniqueKey,
          sourceId: t.sourceId,
          url: 'https://cdn.example.com/audio_$resolveCount.m4a',
          fetchedAt: DateTime.now(),
          expiresAt: DateTime.now(),
          format: 'M4A',
          mimeType: 'audio/mp4',
        );
      },
    );

    expect(err, isNull);
    expect(resolveCount, 2);
    final savedTrack = await store.findCompleteLocalTrack(track);
    expect(savedTrack, isNotNull);
    expect(await File.fromUri(Uri.parse(savedTrack!.id)).readAsBytes(), payload);
  });

  test('on 403, restarts from byte 0 if refreshed format changes', () async {
    final m4aData = List<int>.generate(8, (i) => i);
    final webmData = List<int>.generate(6, (i) => i + 100);
    var resolveCount = 0;
    var triggered403 = false;

    final store = OfflineDownloadStore(
      directoryProvider: () async => tempDir,
      chunkSize: 4,
      httpClientFactory: () => _FakeHttpClient((uri, headers) async {
        final range = headers.value('range') ?? '';
        if (uri.path.endsWith('.m4a') && range == 'bytes=4-7' && !triggered403) {
          triggered403 = true;
          return _FakeResponse(statusCode: HttpStatus.forbidden, body: const []);
        }
        final isWebm = uri.path.endsWith('.webm');
        final data = isWebm ? webmData : m4aData;
        final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range)!;
        final start = int.parse(match.group(1)!);
        final end = int.parse(match.group(2)!).clamp(0, data.length - 1);
        return _FakeResponse(
          statusCode: HttpStatus.partialContent,
          body: data.sublist(start, end + 1),
          headers: {
            'content-type': isWebm ? 'audio/webm' : 'audio/mp4',
            'content-range': 'bytes $start-$end/${data.length}',
          },
        );
      }),
    );

    final err = await store.save(
      track,
      resolveDownload: (t) async {
        resolveCount++;
        final isRefresh = resolveCount == 2;
        return ResolvedAudioUrl(
          trackKey: t.uniqueKey,
          sourceId: t.sourceId,
          url: isRefresh
              ? 'https://cdn.example.com/audio.webm'
              : 'https://cdn.example.com/audio.m4a',
          fetchedAt: DateTime.now(),
          expiresAt: DateTime.now(),
          format: isRefresh ? 'WEBMA_OPUS' : 'M4A',
          mimeType: isRefresh ? 'audio/webm' : 'audio/mp4',
        );
      },
    );

    expect(err, isNull);
    expect(resolveCount, 2);
    final savedTrack = await store.findCompleteLocalTrack(track);
    expect(savedTrack, isNotNull);
    expect(savedTrack!.id, endsWith('.webm'));
    expect(await File.fromUri(Uri.parse(savedTrack.id)).readAsBytes(), webmData);
  });

  test('PlayerController plays complete local file offline for a YouTube track',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = OfflineDownloadStore(
      directoryProvider: () async => tempDir,
      chunkSize: 10,
      httpClientFactory: () => _FakeHttpClient((uri, headers) async {
        return _FakeResponse(
          statusCode: HttpStatus.ok,
          body: const [1, 2, 3, 4],
          headers: {'content-type': 'audio/mp4'},
        );
      }),
    );

    await store.save(
      track,
      resolveDownload: (t) async => ResolvedAudioUrl(
        trackKey: t.uniqueKey,
        sourceId: t.sourceId,
        url: 'https://cdn.example.com/audio.m4a',
        fetchedAt: DateTime.now(),
        expiresAt: DateTime.now(),
        format: 'M4A',
        mimeType: 'audio/mp4',
      ),
    );

    final handler = _RecordingAudioHandler();
    final network = _OfflineNetwork();
    final player = PlayerController(
      audioHandler: handler,
      sourceRegistry: AudioSourceRegistry(sources: const []),
      storage: await StorageService.create(),
      networkService: network,
      downloadStore: store,
    );

    await player.playTrack(track);
    expect(player.lastError, isNull);
    expect(handler.loadedUrls, hasLength(1));
    expect(handler.loadedUrls.single, startsWith('file://'));

    player.dispose();
    await handler.states.close();
    await network.dispose();
  });
}
