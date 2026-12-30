import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/utils/formatters.dart';
import '../../models/artist.dart';
import '../../models/music_collection.dart';
import '../../models/resolved_audio_url.dart';
import '../../models/track.dart';
import 'audio_source.dart';

/// Validated audio-only stream payload returned by [NewPipeAudioSource].
class ValidatedAudioStream {
  const ValidatedAudioStream({
    required this.url,
    required this.mimeType,
    required this.format,
    required this.bitrate,
    this.itag,
  });

  final String url;
  final String mimeType;
  final String format;
  final int bitrate;
  final int? itag;
}

/// YouTube search, channel browsing, and strict AUDIO-ONLY stream source
/// powered on-device by `NewPipeExtractor v0.27.1` over a Kotlin
/// [MethodChannel] (`com.example.music_app/newpipe`).
///
/// Audio URLs come ONLY from `StreamInfo.audioStreams`, are validated both
/// natively and in Dart, and are NEVER cached or persisted.
class NewPipeAudioSource implements AudioSource {
  NewPipeAudioSource({
    MethodChannel? channel,
    this.requestTimeout = const Duration(seconds: 25),
    bool? isAndroidOverride,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _isAndroidOverride = isAndroidOverride;

  static const String sourceIdValue = 'newpipe';
  static const String channelName = 'com.example.music_app/newpipe';
  static const int maxSearchResults = 7;

  /// Must stay in sync with `NewPipeDownloader.DEFAULT_USER_AGENT`.
  static const String defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0';

  static const Set<String> _supportedDownloadFormats = {
    'M4A',
    'WEBMA_OPUS',
    'WEBMA',
  };

  static const Set<String> _supportedAudioFormats = {
    'M4A',
    'WEBMA_OPUS',
    'WEBMA',
    'OPUS',
    'OGG',
    'MP3',
    'FLAC',
    'WAV',
    'ALAC',
    'MP2',
    'AIFF',
    'AIF',
  };

  final MethodChannel _channel;
  final Duration requestTimeout;
  final bool? _isAndroidOverride;

  bool get _isAndroid => _isAndroidOverride ?? Platform.isAndroid;

  @override
  String get id => sourceIdValue;

  @override
  String get displayName => 'YouTube';

  @override
  String get description =>
      'YouTube audio-only playback and search powered on-device by NewPipeExtractor v0.27.1.';

  @override
  bool get isEnabled => _isAndroid;

  @override
  bool get isConfigured => _isAndroid;

  @override
  bool get supportsBrowseFeeds => true;

  @override
  bool get supportsDownloads => _isAndroid;

  @override
  String get authorizationNote =>
      'Audio-only streams from StreamInfo.audioStreams. Stream URLs are resolved fresh right before playback or download and never cached or saved.';

  @override
  Future<List<Track>> getPopularTracks({int limit = 7}) =>
      searchTracks('popular music songs', limit: limit.clamp(1, maxSearchResults));

  @override
  Future<List<Track>> getRecommendedTracks({
    String? genre,
    int limit = 7,
  }) {
    final g = (genre == null || genre.trim().isEmpty || genre == 'All')
        ? 'top music hits'
        : '$genre music';
    return searchTracks(g, limit: limit.clamp(1, maxSearchResults));
  }

  @override
  Future<List<MusicCollection>> getFeaturedPlaylists({int limit = 15}) async =>
      const [];

  @override
  Future<List<Track>> getCollectionTracks(
    String collectionId, {
    int limit = 50,
  }) async =>
      const [];

  @override
  Future<List<Track>> getArtistTracks(
    String artistId, {
    int limit = 20,
  }) async {
    final safeUrl = Formatters.sanitizeHttpsUrl(artistId);
    if (safeUrl == null) return const [];
    final raw = await _invoke<List<dynamic>>(
      'getChannelTracks',
      {'url': safeUrl, 'limit': limit},
    );
    return _parseTrackList(raw);
  }

  @override
  Future<SourceSearchResult> search(
    String query, {
    int limit = maxSearchResults,
  }) async {
    final tracks = await searchTracks(
      query,
      limit: limit.clamp(1, maxSearchResults),
    );
    return SourceSearchResult(
      tracks: tracks,
      sourceId: id,
    );
  }

  @override
  Future<List<Track>> searchTracks(
    String query, {
    int limit = maxSearchResults,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    if (!_isAndroid) {
      throw const SourceNotConfiguredException(
        'Online music playback and search are available on Android devices only.',
      );
    }

    final raw = await _invoke<List<dynamic>>(
      'searchTracks',
      {
        'query': trimmed,
        'limit': limit.clamp(1, maxSearchResults),
      },
    );
    return _parseTrackList(raw).take(maxSearchResults).toList();
  }

  @override
  Future<List<Artist>> searchArtists(String query, {int limit = 15}) async =>
      const [];

  @override
  Future<List<MusicCollection>> searchCollections(
    String query, {
    int limit = 15,
  }) async =>
      const [];

  Future<List<Track>> getRelatedTracks(Track track) async {
    final videoUrl = _buildVideoUrl(track);
    if (!_isAndroid || videoUrl == null) return const [];
    final raw = await _invoke<List<dynamic>>(
      'getRelatedTracks',
      {'videoUrl': videoUrl},
    );
    return _parseTrackList(raw);
  }

  @override
  Future<ResolvedAudioUrl> resolveStreamUrl(Track track) =>
      _resolveAudioUrl(track, downloadOnly: false);

  @override
  Future<ResolvedAudioUrl> resolveDownloadUrl(Track track) =>
      _resolveAudioUrl(track, downloadOnly: true);

  Future<ResolvedAudioUrl> _resolveAudioUrl(
    Track track, {
    required bool downloadOnly,
  }) async {
    if (!track.isYouTube) {
      throw const TrackUnavailableException(
        message: 'This track source is not supported.',
        details: 'UNSUPPORTED_SOURCE',
      );
    }
    if (!_isAndroid) {
      throw const SourceNotConfiguredException(
        'Online music playback and search are available on Android devices only.',
      );
    }

    final videoUrl = _buildVideoUrl(track);
    if (videoUrl == null) {
      throw const TrackUnavailableException(
        message: 'Could not find a playable link for this song.',
        details: 'INVALID_VIDEO_URL',
      );
    }

    final raw = await _invoke<Map<dynamic, dynamic>>(
      'getAudioUrl',
      {
        'videoUrl': videoUrl,
        if (downloadOnly) 'download': true,
      },
    );

    if (raw == null) {
      throw const NoAudioStreamException();
    }

    final payload = Map<String, dynamic>.from(raw);
    final validated = validateAudioStreamPayload(payload);
    if (validated == null) {
      throw const NoAudioStreamException(
        details: 'NO_AUDIO_STREAM (rejected by strict audio-only check)',
      );
    }

    if (downloadOnly && !isSupportedDownloadAudio(validated)) {
      throw NoAudioStreamException(
        details:
            'NO_AUDIO_STREAM (unsupported download format: ${validated.format}, mime: ${validated.mimeType})',
      );
    }

    final rawUserAgent = payload['userAgent']?.toString().trim();
    final userAgent = (rawUserAgent != null && rawUserAgent.isNotEmpty)
        ? rawUserAgent
        : defaultUserAgent;

    if (kDebugMode) {
      // Log stream metadata only — never log the full playback URL.
      debugPrint(
        '[VelvetAudio] download=$downloadOnly itag=${validated.itag ?? -1} mime=${validated.mimeType} format=${validated.format} bitrate=${validated.bitrate}kbps',
      );
    }

    final now = DateTime.now();
    return ResolvedAudioUrl(
      trackKey: track.uniqueKey,
      sourceId: track.sourceId,
      url: validated.url,
      fetchedAt: now,
      // Keep expiration immediate so it is never treated as reusable cache.
      expiresAt: now,
      headers: {'User-Agent': userAgent},
      mimeType: validated.mimeType,
      format: validated.format,
      bitrate: validated.bitrate,
      itag: validated.itag,
    );
  }

  /// True when [stream] is an M4A or WEBM audio-only stream suitable for download.
  static bool isSupportedDownloadAudio(ValidatedAudioStream stream) {
    final fmt = stream.format.toUpperCase();
    final mime = stream.mimeType.toLowerCase();
    if (fmt == 'M4A' || mime == 'audio/mp4' || mime == 'audio/x-m4a' || mime == 'audio/m4a') {
      return true;
    }
    if (_supportedDownloadFormats.contains(fmt) || mime == 'audio/webm') {
      return true;
    }
    return false;
  }

  /// Maps a validated download audio stream to its file extension (`m4a` or `webm`).
  static String? downloadExtensionForStream({
    String? format,
    String? mimeType,
  }) {
    final fmt = (format ?? '').trim().toUpperCase();
    final mime = (mimeType ?? '').trim().toLowerCase().split(';').first.trim();
    if (fmt == 'M4A' || mime == 'audio/mp4' || mime == 'audio/x-m4a' || mime == 'audio/m4a') {
      return 'm4a';
    }
    if (fmt == 'WEBMA_OPUS' || fmt == 'WEBMA' || mime == 'audio/webm') {
      return 'webm';
    }
    return null;
  }

  /// Validates a single audio stream payload against Section 0 rules.
  /// Returns `null` if the stream is not a direct progressive HTTP `audio/*` stream.
  static ValidatedAudioStream? validateAudioStreamPayload(
    Map<String, dynamic> map,
  ) {
    // 1. Must be a direct URL when isUrl is supplied.
    if (map.containsKey('isUrl') && map['isUrl'] != true) {
      return null;
    }

    // 2. Must use progressive HTTP delivery (reject HLS, DASH, SS, TORRENT).
    if (map.containsKey('deliveryMethod')) {
      final delivery = map['deliveryMethod']?.toString().trim().toUpperCase();
      if (delivery != 'PROGRESSIVE_HTTP') {
        return null;
      }
    }

    // 3. Reject video or video-only itag types when supplied.
    if (map.containsKey('itagType')) {
      final itagType = map['itagType']?.toString().trim().toUpperCase();
      if (itagType != null && itagType.isNotEmpty && itagType != 'AUDIO') {
        return null;
      }
    }

    // 4. MIME type must start with audio/.
    final mimeType = (map['mimeType']?.toString() ?? '').trim().toLowerCase();
    if (!mimeType.startsWith('audio/')) {
      return null;
    }

    // 5. Format (when supplied) must be a supported audio format.
    final rawFormat = (map['format']?.toString() ?? '').trim().toUpperCase();
    if (rawFormat.isNotEmpty && !_supportedAudioFormats.contains(rawFormat)) {
      return null;
    }

    // 6. URL must be valid HTTPS with host and not an HLS/DASH manifest.
    final url = (map['url']?.toString() ?? '').trim();
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      return null;
    }
    final lowerPath = uri.path.toLowerCase();
    if (lowerPath.endsWith('.m3u8') || lowerPath.endsWith('.mpd')) {
      return null;
    }

    // 7. If the URL has a "mime" query parameter, it must start with "audio".
    for (final entry in uri.queryParametersAll.entries) {
      if (entry.key.toLowerCase() == 'mime') {
        for (final val in entry.value) {
          if (!val.trim().toLowerCase().startsWith('audio')) {
            return null;
          }
        }
      }
    }

    final bitrate = (map['bitrate'] as num?)?.toInt() ?? 0;
    final itag = (map['itag'] as num?)?.toInt();

    return ValidatedAudioStream(
      url: url,
      mimeType: mimeType,
      format: rawFormat.isEmpty ? mimeType : rawFormat,
      bitrate: bitrate < 0 ? 0 : bitrate,
      itag: itag,
    );
  }

  /// Strictly selects the best audio-only stream from [candidates].
  /// Prefers M4A, then other supported audio formats, highest bitrate first.
  /// Throws [NoAudioStreamException] if no candidate passes every check.
  static ValidatedAudioStream selectBestAudioPayload(
    List<Map<String, dynamic>> candidates,
  ) {
    final valid = <ValidatedAudioStream>[];
    for (final candidate in candidates) {
      final parsed = validateAudioStreamPayload(candidate);
      if (parsed != null) valid.add(parsed);
    }
    if (valid.isEmpty) {
      throw const NoAudioStreamException();
    }

    valid.sort((a, b) {
      final aRank = (a.format == 'M4A' || a.mimeType == 'audio/mp4') ? 0 : 1;
      final bRank = (b.format == 'M4A' || b.mimeType == 'audio/mp4') ? 0 : 1;
      final formatCmp = aRank.compareTo(bRank);
      if (formatCmp != 0) return formatCmp;
      return b.bitrate.compareTo(a.bitrate);
    });
    return valid.first;
  }

  /// Clears the native in-memory NewPipeInfoCache (metadata only; no audio URLs
  /// or history are ever cached).
  Future<void> clearCache() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('clearCache');
    } catch (_) {}
  }

  String? _buildVideoUrl(Track track) {
    final pageUrl = Formatters.sanitizeHttpsUrl(track.sourcePageUrl);
    if (pageUrl != null) return pageUrl;
    final videoId = track.youtubeVideoId;
    if (videoId != null && videoId.isNotEmpty) {
      return 'https://www.youtube.com/watch?v=$videoId';
    }
    return null;
  }

  List<Track> _parseTrackList(List<dynamic>? raw) {
    if (raw == null || raw.isEmpty) return const [];
    final tracks = <Track>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final videoId = map['id']?.toString().trim() ?? '';
      if (videoId.isEmpty) continue;

      final videoUrl = Formatters.sanitizeHttpsUrl(
        (map['videoUrl'] ?? map['webpageUrl'])?.toString(),
      );
      final title = (map['title']?.toString() ?? '').trim();
      final channel = ((map['channel'] ?? map['artist'])?.toString() ?? '').trim();
      final artistUrl = Formatters.sanitizeHttpsUrl(map['artistUrl']?.toString());
      final thumbnail = Formatters.sanitizeHttpsUrl(map['thumbnail']?.toString());
      final durationSec = (map['duration'] as num?)?.toInt() ?? 0;

      tracks.add(
        Track(
          id: videoId,
          sourceId: sourceIdValue,
          title: title.isEmpty ? 'Untitled' : title,
          artistName: channel.isEmpty ? 'Unknown Channel' : channel,
          artistId: artistUrl,
          artworkUrl: thumbnail,
          duration: Duration(seconds: durationSec < 0 ? 0 : durationSec),
          isStreamable: true,
          isStreamGated: false,
          sourcePageUrl: videoUrl ?? 'https://www.youtube.com/watch?v=$videoId',
        ),
      );
    }
    return tracks;
  }

  Future<T?> _invoke<T>(String method, Map<String, dynamic> args) async {
    try {
      return await _channel
          .invokeMethod<T>(method, args)
          .timeout(requestTimeout);
    } on TimeoutException {
      throw const ServerException(
        details: 'YouTube request timed out. Please try again.',
      );
    } on PlatformException catch (e) {
      throw mapPlatformException(e);
    } on MissingPluginException {
      throw const SourceNotConfiguredException(
        'The music service is not available in this build.',
      );
    }
  }

  /// Maps native Android NewPipe error codes to user-friendly [AppException]s.
  static AppException mapPlatformException(PlatformException error) {
    final msg = error.message;
    // Keep provider-specific diagnostics out of routine messages, without
    // changing the native error code or its typed error classification.
    final serviceSpecific = msg != null &&
        RegExp(r'youtube|newpipe', caseSensitive: false).hasMatch(msg);
    final userMsg = serviceSpecific ? null : msg;
    switch (error.code) {
      case 'NO_INTERNET':
        return NoInternetException(details: msg);
      case 'RATE_LIMITED':
        return ServerException(statusCode: 429, details: msg);
      case 'LIVE_STREAM':
        return LiveStreamException(details: msg);
      case 'NO_AUDIO_STREAM':
        return NoAudioStreamException(details: msg);
      case 'UNAVAILABLE':
        return TrackUnavailableException(message: userMsg, details: error.code);
      case 'NETWORK_ERROR':
        return ServerException(details: msg);
      case 'EXTRACTION_ERROR':
      case 'NEWPIPE_ERROR':
        return LoadingFailureException(
          userMsg ?? 'Could not load music right now. Please try again.',
          details: error.code,
        );
      default:
        return LoadingFailureException(
          userMsg ?? 'The music service encountered an error. Please try again.',
          details: error.code,
        );
    }
  }
}
