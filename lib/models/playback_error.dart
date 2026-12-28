/// User-facing playback error payload surfaced by [PlayerController].
class PlaybackError {
  const PlaybackError({
    required this.message,
    this.trackTitle,
    this.canRetry = true,
    required this.timestamp,
  });

  final String message;
  final String? trackTitle;
  final bool canRetry;
  final DateTime timestamp;
}
