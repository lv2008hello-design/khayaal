/// Freshly resolved audio-only stream URL along with stream metadata.
///
/// Resolved URLs for YouTube tracks are never cached or persisted to disk.
class ResolvedAudioUrl {
  const ResolvedAudioUrl({
    required this.trackKey,
    required this.sourceId,
    required this.url,
    required this.fetchedAt,
    required this.expiresAt,
    this.mirrorUrls = const [],
    this.headers = const {},
    this.mimeType,
    this.format,
    this.bitrate,
    this.itag,
  });

  final String trackKey;
  final String sourceId;
  final String url;
  final DateTime fetchedAt;
  final DateTime expiresAt;
  final List<String> mirrorUrls;
  final Map<String, String> headers;
  final String? mimeType;
  final String? format;
  final int? bitrate;
  final int? itag;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// Returns the primary URL followed by any fallback mirror URLs.
  List<String> get candidates {
    final seen = <String>{url};
    final result = <String>[url];
    for (final mirror in mirrorUrls) {
      if (mirror.isNotEmpty && seen.add(mirror)) {
        result.add(mirror);
      }
    }
    return result;
  }
}
