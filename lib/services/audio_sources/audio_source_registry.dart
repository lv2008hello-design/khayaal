import '../../core/errors/app_exceptions.dart';
import '../../models/artist.dart';
import '../../models/music_collection.dart';
import '../../models/resolved_audio_url.dart';
import '../../models/track.dart';
import 'audio_source.dart';
import 'newpipe_audio_source.dart';

/// Coordinates registered music sources and caches resolved URLs for any
/// authorized direct-audio sources registered in Velvet.
class AudioSourceRegistry {
  AudioSourceRegistry({
    required List<AudioSource> sources,
    this.defaultUrlTtl = const Duration(minutes: 12),
    String? initialSourceId,
  })  : _sources = List<AudioSource>.from(sources),
        _selectedSourceId = initialSourceId;

  final List<AudioSource> _sources;
  final Duration defaultUrlTtl;
  String? _selectedSourceId;
  final Map<String, ResolvedAudioUrl> _urlCache = {};
  final Map<String, Future<ResolvedAudioUrl>> _inFlightResolutions = {};

  String? get selectedSourceId => _selectedSourceId;

  void selectSource(String? sourceId) {
    _selectedSourceId = sourceId;
  }

  List<AudioSource> get allSources => List.unmodifiable(_sources);

  List<AudioSource> get activeSources =>
      _sources.where((s) => s.isEnabled && s.isConfigured).toList();

  AudioSource get primarySource {
    final active = activeSources;
    if (active.isEmpty) {
      throw const SourceNotConfiguredException(
        'No music source is configured on this platform.',
      );
    }
    final selected = _selectedSourceId;
    if (selected != null && selected.isNotEmpty) {
      for (final s in active) {
        if (s.id == selected) return s;
      }
    }
    return active.first;
  }

  AudioSource get browseSource {
    final active = activeSources;
    if (active.isEmpty) {
      throw const SourceNotConfiguredException(
        'No music source is configured on this platform.',
      );
    }
    final selected = _selectedSourceId;
    if (selected != null && selected.isNotEmpty) {
      for (final s in active) {
        if (s.id == selected && s.supportsBrowseFeeds) return s;
      }
    }
    for (final s in active) {
      if (s.supportsBrowseFeeds) return s;
    }
    return active.first;
  }

  AudioSource sourceById(String sourceId) {
    for (final source in _sources) {
      if (source.id == sourceId) return source;
    }
    return primarySource;
  }

  Future<List<Track>> getRelatedTracks(Track track) async {
    final source = sourceById(track.sourceId);
    if (source is! NewPipeAudioSource) return const [];
    return source.getRelatedTracks(track);
  }

  Future<List<Track>> getPopularTracks({int limit = 7}) =>
      browseSource.getPopularTracks(limit: limit);

  Future<List<Track>> getRecommendedTracks({String? genre, int limit = 7}) =>
      browseSource.getRecommendedTracks(genre: genre, limit: limit);

  Future<List<MusicCollection>> getFeaturedPlaylists({int limit = 15}) =>
      browseSource.getFeaturedPlaylists(limit: limit);

  Future<List<Track>> getCollectionTracks(
    String sourceId,
    String collectionId, {
    int limit = 50,
  }) =>
      sourceById(sourceId).getCollectionTracks(collectionId, limit: limit);

  Future<List<Track>> getArtistTracks(
    String sourceId,
    String artistId, {
    int limit = 20,
  }) =>
      sourceById(sourceId).getArtistTracks(artistId, limit: limit);

  Future<SourceSearchResult> search(String query, {int limit = 7}) =>
      primarySource.search(query, limit: limit);

  Future<List<Track>> searchTracks(String query, {int limit = 7}) =>
      primarySource.searchTracks(query, limit: limit);

  Future<List<Artist>> searchArtists(String query, {int limit = 15}) =>
      primarySource.searchArtists(query, limit: limit);

  Future<List<MusicCollection>> searchCollections(
    String query, {
    int limit = 15,
  }) =>
      primarySource.searchCollections(query, limit: limit);

  /// Resolves an audio URL for [track].
  ///
  /// YouTube audio URLs are resolved fresh immediately before playback and
  /// are NEVER cached or persisted. Legacy removed sources throw
  /// [TrackUnavailableException].
  Future<ResolvedAudioUrl> resolveStreamUrl(
    Track track, {
    bool forceRefresh = false,
  }) async {
    if (track.isUnsupportedSource) {
      throw const TrackUnavailableException(
        message: 'This saved Internet Archive song is no longer available.',
        details: 'UNSUPPORTED_SOURCE',
      );
    }
    if (track.isYouTube) {
      if (track.isStreamGated) {
        throw const ContentRestrictedException();
      }
      final source = sourceById(track.sourceId);
      return source.resolveStreamUrl(track);
    }
    if (track.isStreamGated || !track.isStreamable) {
      throw const ContentRestrictedException();
    }

    final key = track.uniqueKey;
    if (!forceRefresh) {
      final cached = _urlCache[key];
      if (cached != null && !cached.isExpired) {
        return cached;
      }
    } else {
      _urlCache.remove(key);
    }

    final pending = _inFlightResolutions[key];
    if (pending != null && !forceRefresh) {
      return pending;
    }

    final source = sourceById(track.sourceId);
    final future = source.resolveStreamUrl(track).then((resolved) {
      _urlCache[key] = resolved;
      return resolved;
    }).whenComplete(() {
      _inFlightResolutions.remove(key);
    });

    _inFlightResolutions[key] = future;
    return future;
  }

  /// Resolves a fresh audio-only URL for offline download.
  /// Always fetches a fresh URL and never reads or writes the cache.
  Future<ResolvedAudioUrl> resolveDownloadUrl(Track track) async {
    if (track.isUnsupportedSource) {
      throw const TrackUnavailableException(
        message: 'This saved Internet Archive song is no longer available.',
        details: 'UNSUPPORTED_SOURCE',
      );
    }
    if (track.isStreamGated || (!track.isYouTube && !track.isStreamable)) {
      throw const ContentRestrictedException();
    }
    final source = sourceById(track.sourceId);
    if (!source.supportsDownloads) {
      throw const ContentRestrictedException();
    }
    return source.resolveDownloadUrl(track);
  }

  void invalidateUrl(String trackKey) {
    _urlCache.remove(trackKey);
  }

  void clearUrlCache() {
    _urlCache.clear();
  }

  int get cachedUrlCount => _urlCache.length;
}
