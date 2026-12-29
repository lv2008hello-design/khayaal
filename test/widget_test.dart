import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/controllers/library_controller.dart';
import 'package:music_app/controllers/search_controller.dart';
import 'package:music_app/core/errors/app_exceptions.dart';
import 'package:music_app/core/utils/formatters.dart';
import 'package:music_app/models/artist.dart';
import 'package:music_app/models/music_collection.dart';
import 'package:music_app/models/resolved_audio_url.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/audio_sources/audio_source.dart';
import 'package:music_app/services/audio_sources/audio_source_registry.dart';
import 'package:music_app/services/audio_sources/newpipe_audio_source.dart';
import 'package:music_app/services/network_service.dart';
import 'package:music_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OnlineNetworkService extends NetworkService {
  @override
  Future<bool> checkOnline() async => true;
}

class _FakeAudioSource implements AudioSource {
  _FakeAudioSource({
    this.id = 'newpipe',
    this.tracksToReturn = const [],
  });

  @override
  final String id;
  @override
  String get displayName => 'Fake YouTube Source';
  final List<Track> tracksToReturn;
  int resolveCalls = 0;

  @override
  String get description => 'Unit test source';
  @override
  bool get isEnabled => true;
  @override
  bool get isConfigured => true;
  @override
  bool get supportsBrowseFeeds => true;
  @override
  bool get supportsDownloads => false;
  @override
  String get authorizationNote => 'Test only';

  @override
  Future<ResolvedAudioUrl> resolveDownloadUrl(Track track) async =>
      throw const ContentRestrictedException();

  @override
  Future<List<Track>> getPopularTracks({int limit = 7}) async => tracksToReturn;
  @override
  Future<List<Track>> getRecommendedTracks({String? genre, int limit = 7}) async =>
      tracksToReturn;
  @override
  Future<List<MusicCollection>> getFeaturedPlaylists({int limit = 15}) async => [];
  @override
  Future<List<Track>> getCollectionTracks(String collectionId, {int limit = 50}) async => [];
  @override
  Future<List<Track>> getArtistTracks(String artistId, {int limit = 20}) async => [];
  @override
  Future<SourceSearchResult> search(String query, {int limit = 7}) async =>
      SourceSearchResult(tracks: tracksToReturn, sourceId: id);
  @override
  Future<List<Track>> searchTracks(String query, {int limit = 7}) async =>
      tracksToReturn;
  @override
  Future<List<Artist>> searchArtists(String query, {int limit = 15}) async => [];
  @override
  Future<List<MusicCollection>> searchCollections(String query, {int limit = 15}) async => [];

  @override
  Future<ResolvedAudioUrl> resolveStreamUrl(Track track) async {
    resolveCalls++;
    final now = DateTime.now();
    return ResolvedAudioUrl(
      trackKey: track.uniqueKey,
      sourceId: id,
      url: 'https://rr1---sn-test.googlevideo.com/videoplayback?mime=audio%2Fmp4&id=${track.id}&n=$resolveCalls',
      fetchedAt: now,
      expiresAt: now,
      mimeType: 'audio/mp4',
      format: 'M4A',
      bitrate: 128,
      itag: 140,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Formatters format duration, counts, and HTTPS URLs cleanly', () {
    expect(Formatters.duration(const Duration(seconds: 65)), '1:05');
    expect(Formatters.duration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    expect(Formatters.compactCount(950), '950');
    expect(Formatters.compactCount(12500), '13K');
    expect(Formatters.compactCount(2400000), '2.4M');
    expect(Formatters.sanitizeHttpsUrl('http://cdn.example.com/a.mp3'), 'https://cdn.example.com/a.mp3');
  });

  test('StorageService purges legacy history keys and keeps library data intact', () async {
    SharedPreferences.setMockInitialValues({
      'recently_played_v1': '[{"id":"old","sourceId":"newpipe","title":"Old","artistName":"A"}]',
      'recent_searches_v1': ['old search'],
    });
    final storage = await StorageService.create();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('recently_played_v1'), isFalse);
    expect(prefs.containsKey('recent_searches_v1'), isFalse);

    final library = LibraryController(storage);
    const track = Track(
      id: 'dQw4w9WgXcQ',
      sourceId: 'newpipe',
      title: 'Sample Song',
      artistName: 'Test Channel',
      duration: Duration(seconds: 212),
      sourcePageUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );
    await library.toggleLike(track);
    expect(library.isLiked(track), isTrue);

    final playlist = await library.createPlaylist(name: 'Favorites');
    expect(await library.addTrackToPlaylist(playlist.id, track), isTrue);
    expect(await library.addTrackToPlaylist(playlist.id, track), isFalse);
    await library.removeTrackFromPlaylist(playlist.id, track);
    expect(library.getPlaylistById(playlist.id)?.tracks, isEmpty);
  });

  test('Old saved YouTube tracks stay playable even when persisted as non-streamable', () {
    final oldSavedYouTube = Track.fromJson({
      'id': 'dQw4w9WgXcQ',
      'sourceId': 'newpipe',
      'title': 'Saved YouTube Song',
      'artistName': 'Test Channel',
      'isStreamable': false,
      'isStreamGated': false,
      'sourcePageUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    });
    expect(oldSavedYouTube.isYouTube, isTrue);
    expect(oldSavedYouTube.isUnsupportedSource, isFalse);
    expect(oldSavedYouTube.canStream, isTrue);
  });

  test('Old saved Internet Archive tracks stay in library but show as unavailable', () async {
    SharedPreferences.setMockInitialValues({
      'liked_tracks_v1':
          '[{"id":"legacy::song.mp3","sourceId":"internet_archive","title":"Old Archive Song","artistName":"Artist","isStreamable":true}]',
    });
    final storage = await StorageService.create();
    final library = LibraryController(storage);

    expect(library.likedTracks.length, 1);
    final oldArchiveTrack = library.likedTracks.first;
    expect(oldArchiveTrack.isUnsupportedSource, isTrue);
    expect(oldArchiveTrack.canStream, isFalse);

    final registry = AudioSourceRegistry(sources: [NewPipeAudioSource(isAndroidOverride: true)]);
    expect(
      () => registry.resolveStreamUrl(oldArchiveTrack),
      throwsA(isA<TrackUnavailableException>()),
    );
  });

  test('Track identifies YouTube video IDs accurately', () {
    const ytDirect = Track(
      id: 'dQw4w9WgXcQ',
      sourceId: 'newpipe',
      title: 'Song',
      artistName: 'Channel',
    );
    expect(ytDirect.isYouTube, isTrue);
    expect(ytDirect.youtubeVideoId, 'dQw4w9WgXcQ');

    const ytFromUrl = Track(
      id: 'custom_id',
      sourceId: 'newpipe',
      title: 'Song',
      artistName: 'Channel',
      sourcePageUrl: 'https://www.youtube.com/watch?v=M7lc1UVf-VE',
    );
    expect(ytFromUrl.youtubeVideoId, 'M7lc1UVf-VE');

    const other = Track(
      id: 'x1',
      sourceId: 'other_demo',
      title: 'Local',
      artistName: 'Artist',
    );
    expect(other.isYouTube, isFalse);
    expect(other.youtubeVideoId, isNull);
  });

  group('Strict audio-only validation (Section 0 & Section 5 proof)', () {
    test('rejects video-only, video+audio, HLS, and DASH streams', () {
      const candidates = [
        // Video-only stream (MP4 / VIDEO_ONLY)
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=video%2Fmp4',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'VIDEO_ONLY',
          'mimeType': 'video/mp4',
          'format': 'MPEG_4',
          'bitrate': 1500,
          'itag': 137,
        },
        // Video+audio muxed stream
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=video%2Fmp4',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'VIDEO',
          'mimeType': 'video/mp4',
          'format': 'MPEG_4',
          'bitrate': 800,
          'itag': 18,
        },
        // HLS stream
        {
          'url': 'https://manifest.googlevideo.com/api/manifest/hls_playlist/index.m3u8',
          'isUrl': true,
          'deliveryMethod': 'HLS',
          'itagType': 'AUDIO',
          'mimeType': 'audio/mp4',
          'format': 'M4A',
          'bitrate': 128,
          'itag': 234,
        },
        // DASH stream
        {
          'url': 'https://manifest.googlevideo.com/api/manifest/dash/stream.mpd',
          'isUrl': true,
          'deliveryMethod': 'DASH',
          'itagType': 'AUDIO',
          'mimeType': 'audio/webm',
          'format': 'WEBMA_OPUS',
          'bitrate': 160,
          'itag': 251,
        },
        // Non-audio mime query parameter disguised on audio metadata
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=video%2Fwebm',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/webm',
          'format': 'WEBMA',
          'bitrate': 160,
          'itag': 251,
        },
        // Non-direct URL (isUrl = false)
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fmp4',
          'isUrl': false,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/mp4',
          'format': 'M4A',
          'bitrate': 128,
          'itag': 140,
        },
      ];

      for (final c in candidates) {
        expect(NewPipeAudioSource.validateAudioStreamPayload(c), isNull);
      }

      expect(
        () => NewPipeAudioSource.selectBestAudioPayload(candidates),
        throwsA(isA<NoAudioStreamException>()),
      );
    });

    test('returns NO_AUDIO_STREAM when no audio streams exist', () {
      expect(
        () => NewPipeAudioSource.selectBestAudioPayload(const []),
        throwsA(
          isA<NoAudioStreamException>()
              .having((e) => e.details, 'details', contains('NO_AUDIO_STREAM')),
        ),
      );
    });

    test('prefers M4A over other supported audio formats, highest bitrate first', () {
      final selected = NewPipeAudioSource.selectBestAudioPayload(const [
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fwebm&id=1',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/webm',
          'format': 'WEBMA_OPUS',
          'bitrate': 160,
          'itag': 251,
        },
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fmp4&id=2',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/mp4',
          'format': 'M4A',
          'bitrate': 96,
          'itag': 139,
        },
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fmp4&id=3',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/mp4',
          'format': 'M4A',
          'bitrate': 128,
          'itag': 140,
        },
      ]);

      expect(selected.format, 'M4A');
      expect(selected.mimeType, 'audio/mp4');
      expect(selected.bitrate, 128);
      expect(selected.itag, 140);
    });

    test('falls back to highest-bitrate supported audio format when no M4A exists', () {
      final selected = NewPipeAudioSource.selectBestAudioPayload(const [
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fwebm&id=1',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/webm',
          'format': 'WEBMA_OPUS',
          'bitrate': 64,
          'itag': 249,
        },
        {
          'url': 'https://rr1.googlevideo.com/videoplayback?mime=audio%2Fwebm&id=2',
          'isUrl': true,
          'deliveryMethod': 'PROGRESSIVE_HTTP',
          'itagType': 'AUDIO',
          'mimeType': 'audio/webm',
          'format': 'WEBMA_OPUS',
          'bitrate': 160,
          'itag': 251,
        },
      ]);

      expect(selected.format, 'WEBMA_OPUS');
      expect(selected.bitrate, 160);
      expect(selected.itag, 251);
    });

    test('resolveStreamUrl rejects non-audio payload from native channel with NO_AUDIO_STREAM', () async {
      const channel = MethodChannel('com.example.music_app/newpipe_test_reject');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAudioUrl') {
          return {
            'url': 'https://rr1.googlevideo.com/videoplayback?mime=video%2Fmp4',
            'mimeType': 'video/mp4',
            'format': 'MPEG_4',
            'bitrate': 500,
            'itag': 18,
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
      const track = Track(
        id: 'dQw4w9WgXcQ',
        sourceId: 'newpipe',
        title: 'Song',
        artistName: 'Channel',
        sourcePageUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      );

      expect(
        () => source.resolveStreamUrl(track),
        throwsA(isA<NoAudioStreamException>()),
      );
    });
  });

  test('NewPipeAudioSource maps all native errors cleanly', () {
    expect(
      NewPipeAudioSource.mapPlatformException(
        PlatformException(code: 'NO_INTERNET', message: 'offline'),
      ),
      isA<NoInternetException>(),
    );
    expect(
      NewPipeAudioSource.mapPlatformException(
        PlatformException(code: 'RATE_LIMITED', message: '429'),
      ),
      isA<ServerException>(),
    );
    expect(
      NewPipeAudioSource.mapPlatformException(
        PlatformException(code: 'LIVE_STREAM', message: 'live'),
      ),
      isA<LiveStreamException>(),
    );
    expect(
      NewPipeAudioSource.mapPlatformException(
        PlatformException(code: 'NO_AUDIO_STREAM', message: 'none'),
      ),
      isA<NoAudioStreamException>(),
    );
    expect(
      NewPipeAudioSource.mapPlatformException(
        PlatformException(code: 'UNAVAILABLE', message: 'private'),
      ),
      isA<TrackUnavailableException>(),
    );
    expect(
      NewPipeAudioSource.mapPlatformException(
        PlatformException(code: 'EXTRACTION_ERROR', message: 'parse error'),
      ),
      isA<LoadingFailureException>(),
    );
  });

  test('Provider-specific errors use neutral wording in the UI', () {
    for (final code in ['UNAVAILABLE', 'EXTRACTION_ERROR', 'NEWPIPE_ERROR', 'UNKNOWN']) {
      final mapped = NewPipeAudioSource.mapPlatformException(
        PlatformException(code: code, message: 'YouTube / NewPipe service error'),
      );
      expect(mapped.userMessage.toLowerCase(), isNot(contains('youtube')));
      expect(mapped.userMessage.toLowerCase(), isNot(contains('newpipe')));
    }
    final privateTrack = NewPipeAudioSource.mapPlatformException(
      PlatformException(code: 'UNAVAILABLE', message: 'This track is private.'),
    );
    expect(privateTrack.userMessage, 'This track is private.');
  });

  test('AudioSourceRegistry allows YouTube and never caches YouTube stream URLs', () async {
    final fakeYt = _FakeAudioSource(id: 'newpipe');
    final registry = AudioSourceRegistry(sources: [fakeYt]);
    const track = Track(
      id: 'dQw4w9WgXcQ',
      sourceId: 'newpipe',
      title: 'YouTube Song',
      artistName: 'Channel',
      sourcePageUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );

    final first = await registry.resolveStreamUrl(track);
    final second = await registry.resolveStreamUrl(track);

    expect(first.url, isNot(second.url));
    expect(fakeYt.resolveCalls, 2);
    expect(registry.cachedUrlCount, 0);
  });

  test('SearchController deduplicates and caps results to strictly 7', () async {
    final sample = [
      ...List.generate(
        10,
        (i) => Track(
          id: 'vid_$i'.padRight(11, 'a'),
          sourceId: 'newpipe',
          title: 'YouTube Song $i',
          artistName: 'Channel $i',
          isStreamable: true,
        ),
      ),
      const Track(
        id: 'dup_9999999',
        sourceId: 'newpipe',
        title: 'youtube song 0',
        artistName: 'channel 0',
        isStreamable: true,
      ),
    ];

    final registry = AudioSourceRegistry(
      sources: [_FakeAudioSource(id: 'newpipe', tracksToReturn: sample)],
    );
    final controller = MusicSearchController(
      sourceRegistry: registry,
      networkService: _OnlineNetworkService(),
    );

    await controller.search('song');
    expect(controller.tracks.length, 7);
    expect(controller.tracks.any((t) => t.id == 'dup_9999999'), isFalse);
  });
}
