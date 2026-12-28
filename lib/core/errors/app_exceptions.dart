/// Typed errors used across audio sources, networking, and playback.
sealed class AppException implements Exception {
  const AppException(this.userMessage, {this.details, this.canRetry = true});

  final String userMessage;
  final String? details;
  final bool canRetry;

  @override
  String toString() => details != null ? '$userMessage ($details)' : userMessage;
}

class NoInternetException extends AppException {
  const NoInternetException({String? details})
      : super(
          'No internet connection. Check your Wi-Fi or mobile data and try again.',
          details: details,
        );
}

class ServerException extends AppException {
  const ServerException({this.statusCode, String? details})
      : super(
          statusCode == 429
              ? 'Too many requests right now. Please wait a moment and retry.'
              : 'The music service is temporarily unavailable. Please try again.',
          details: details ?? (statusCode != null ? 'HTTP $statusCode' : null),
        );

  final int? statusCode;
}

class ExpiredUrlException extends AppException {
  const ExpiredUrlException({String? details})
      : super(
          'The audio stream link expired. Refreshing an authorized stream…',
          details: details,
        );
}

class InvalidUrlException extends AppException {
  const InvalidUrlException({String? details})
      : super(
          'Could not retrieve a valid playable audio URL for this track.',
          details: details,
        );
}

class UnsupportedFormatException extends AppException {
  const UnsupportedFormatException({String? details})
      : super(
          'This audio format is not supported on your device.',
          details: details,
          canRetry: false,
        );
}

class ContentRestrictedException extends AppException {
  const ContentRestrictedException({String? details})
      : super(
          'This track is gated or unavailable for streaming.',
          details: details,
          canRetry: false,
        );
}

class NoAudioStreamException extends AppException {
  const NoAudioStreamException({String? details})
      : super(
          'No audio-only stream is available for this track.',
          details: details ?? 'NO_AUDIO_STREAM',
          canRetry: false,
        );
}

class LiveStreamException extends AppException {
  const LiveStreamException({String? details})
      : super(
          'Live streams are not supported for audio-only playback.',
          details: details ?? 'LIVE_STREAM',
          canRetry: false,
        );
}

class TrackUnavailableException extends AppException {
  const TrackUnavailableException({String? message, String? details})
      : super(
          message ?? 'This track is unavailable.',
          details: details ?? 'UNAVAILABLE',
          canRetry: false,
        );
}

class SourceNotConfiguredException extends AppException {
  const SourceNotConfiguredException(super.userMessage, {super.details})
      : super(canRetry: false);
}

class PlaybackException extends AppException {
  const PlaybackException(super.userMessage, {super.details, super.canRetry});
}

class LoadingFailureException extends AppException {
  const LoadingFailureException(super.userMessage, {super.details});
}

/// Converts arbitrary exceptions into clear, user-understandable [AppException]s.
AppException mapToAppException(Object error) {
  if (error is AppException) return error;
  final raw = error.toString();
  final lower = raw.toLowerCase();

  if (lower.contains('socketexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('network is unreachable') ||
      lower.contains('connection closed') ||
      lower.contains('software caused connection abort') ||
      lower.contains('no address associated')) {
    return NoInternetException(details: raw);
  }
  if (lower.contains('timeoutexception') || lower.contains('timed out')) {
    return const ServerException(details: 'Request timed out');
  }
  if (lower.contains('403') || lower.contains('410') || lower.contains('expired') || lower.contains('signature')) {
    return ExpiredUrlException(details: raw);
  }
  if (lower.contains('404')) {
    return InvalidUrlException(details: raw);
  }
  if (lower.contains('429')) {
    return ServerException(statusCode: 429, details: raw);
  }
  if (lower.contains('format') ||
      lower.contains('codec') ||
      lower.contains('unrecognizedinputformatexception') ||
      lower.contains('unsupported')) {
    return UnsupportedFormatException(details: raw);
  }
  if (lower.contains('source error') || lower.contains('playerexception')) {
    return PlaybackException(
      'Unable to play this audio stream right now. Trying another source or retry later.',
      details: raw,
    );
  }
  return LoadingFailureException(
    'Something went wrong while loading this content. Please try again.',
    details: raw,
  );
}
