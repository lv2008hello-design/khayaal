import '../core/utils/formatters.dart';

/// Represents a playable music track retrieved from an authorized source.
class Track {
  const Track({
    required this.id,
    required this.sourceId,
    required this.title,
    required this.artistName,
    this.artistId,
    this.albumTitle,
    this.artworkUrl,
    this.artworkFallbackUrls = const [],
    this.duration = Duration.zero,
    this.genre,
    this.mood,
    this.playCount = 0,
    this.favoriteCount = 0,
    this.releaseDate,
    this.isStreamable = true,
    this.isStreamGated = false,
    this.initialStreamUrl,
    this.streamMirrors = const [],
    this.sourcePageUrl,
  });

  final String id;
  final String sourceId;
  final String title;
  final String artistName;
  final String? artistId;
  final String? albumTitle;
  final String? artworkUrl;
  final List<String> artworkFallbackUrls;
  final Duration duration;
  final String? genre;
  final String? mood;
  final int playCount;
  final int favoriteCount;
  final DateTime? releaseDate;
  final bool isStreamable;
  final bool isStreamGated;

  /// Optional initial authorized URL returned with catalog metadata (never persisted).
  final String? initialStreamUrl;
  final List<String> streamMirrors;

  /// Canonical webpage URL on the authorized source (used by on-device yt-dlp
  /// to resolve a fresh stream URL across app restarts without storing audio URLs).
  final String? sourcePageUrl;

  /// Globally unique key combining source and track ID.
  String get uniqueKey => '$sourceId:$id';

  bool get isUnsupportedSource => sourceId == 'internet_archive';

  bool get isYouTube => sourceId == 'newpipe' || sourceId == 'youtube';

  bool get canStream {
    if (isUnsupportedSource) return false;
    if (isYouTube) return !isStreamGated;
    return isStreamable && !isStreamGated;
  }

  /// Returns an 11-character YouTube video ID when available.
  String? get youtubeVideoId {
    if (!isYouTube) return null;
    final idRegex = RegExp(r'^[a-zA-Z0-9_-]{11}$');
    if (idRegex.hasMatch(id)) return id;
    final url = sourcePageUrl;
    if (url == null) return null;
    for (final pattern in [
      RegExp(r'[?&]v=([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtu\.be/([a-zA-Z0-9_-]{11})'),
      RegExp(r'/shorts/([a-zA-Z0-9_-]{11})'),
      RegExp(r'/embed/([a-zA-Z0-9_-]{11})'),
    ]) {
      final match = pattern.firstMatch(url);
      if (match != null) return match.group(1);
    }
    return null;
  }

  Track copyWith({
    String? id,
    String? sourceId,
    String? title,
    String? artistName,
    String? artistId,
    String? albumTitle,
    String? artworkUrl,
    List<String>? artworkFallbackUrls,
    Duration? duration,
    String? genre,
    String? mood,
    int? playCount,
    int? favoriteCount,
    DateTime? releaseDate,
    bool? isStreamable,
    bool? isStreamGated,
    String? initialStreamUrl,
    List<String>? streamMirrors,
    String? sourcePageUrl,
  }) {
    return Track(
      id: id ?? this.id,
      sourceId: sourceId ?? this.sourceId,
      title: title ?? this.title,
      artistName: artistName ?? this.artistName,
      artistId: artistId ?? this.artistId,
      albumTitle: albumTitle ?? this.albumTitle,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      artworkFallbackUrls: artworkFallbackUrls ?? this.artworkFallbackUrls,
      duration: duration ?? this.duration,
      genre: genre ?? this.genre,
      mood: mood ?? this.mood,
      playCount: playCount ?? this.playCount,
      favoriteCount: favoriteCount ?? this.favoriteCount,
      releaseDate: releaseDate ?? this.releaseDate,
      isStreamable: isStreamable ?? this.isStreamable,
      isStreamGated: isStreamGated ?? this.isStreamGated,
      initialStreamUrl: initialStreamUrl ?? this.initialStreamUrl,
      streamMirrors: streamMirrors ?? this.streamMirrors,
      sourcePageUrl: sourcePageUrl ?? this.sourcePageUrl,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourceId': sourceId,
      'title': title,
      'artistName': artistName,
      'artistId': artistId,
      'albumTitle': albumTitle,
      'artworkUrl': artworkUrl,
      'artworkFallbackUrls': artworkFallbackUrls,
      'durationMs': duration.inMilliseconds,
      'genre': genre,
      'mood': mood,
      'playCount': playCount,
      'favoriteCount': favoriteCount,
      'releaseDate': releaseDate?.toIso8601String(),
      'isStreamable': isStreamable,
      'isStreamGated': isStreamGated,
      if (sourcePageUrl != null) 'sourcePageUrl': sourcePageUrl,
    };
  }

  factory Track.fromJson(Map<String, dynamic> json) {
    final fallbackRaw = json['artworkFallbackUrls'];
    final fallbacks = fallbackRaw is List
        ? fallbackRaw
            .map((e) => Formatters.sanitizeHttpsUrl(e?.toString()))
            .whereType<String>()
            .toList()
        : const <String>[];

    return Track(
      id: json['id']?.toString() ?? '',
      sourceId: json['sourceId']?.toString() ?? 'newpipe',
      title: json['title']?.toString() ?? 'Untitled Track',
      artistName: json['artistName']?.toString() ?? 'Unknown Artist',
      artistId: json['artistId']?.toString(),
      albumTitle: json['albumTitle']?.toString(),
      artworkUrl: Formatters.sanitizeHttpsUrl(json['artworkUrl']?.toString()),
      artworkFallbackUrls: fallbacks,
      duration: Duration(milliseconds: (json['durationMs'] as num?)?.toInt() ?? 0),
      genre: json['genre']?.toString(),
      mood: json['mood']?.toString(),
      playCount: (json['playCount'] as num?)?.toInt() ?? 0,
      favoriteCount: (json['favoriteCount'] as num?)?.toInt() ?? 0,
      releaseDate: json['releaseDate'] != null
          ? DateTime.tryParse(json['releaseDate'].toString())
          : null,
      isStreamable: json['isStreamable'] as bool? ?? true,
      isStreamGated: json['isStreamGated'] as bool? ?? false,
      sourcePageUrl: Formatters.sanitizeHttpsUrl(json['sourcePageUrl']?.toString()),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Track && other.uniqueKey == uniqueKey;

  @override
  int get hashCode => uniqueKey.hashCode;
}
