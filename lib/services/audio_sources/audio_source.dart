import '../../core/errors/app_exceptions.dart';
import '../../models/artist.dart';
import '../../models/music_collection.dart';
import '../../models/resolved_audio_url.dart';
import '../../models/track.dart';

/// Combined search results returned by an [AudioSource].
class SourceSearchResult {
  const SourceSearchResult({
    this.tracks = const [],
    this.artists = const [],
    this.collections = const [],
    this.sourceId,
  });

  final List<Track> tracks;
  final List<Artist> artists;
  final List<MusicCollection> collections;
  final String? sourceId;

  bool get isEmpty => tracks.isEmpty && artists.isEmpty && collections.isEmpty;
}

/// Modular contract for music metadata and/or authorized streaming sources.
abstract class AudioSource {
  String get id;
  String get displayName;
  String get description;
  bool get isEnabled;
  bool get isConfigured;
  bool get supportsBrowseFeeds;
  bool get supportsDownloads => false;
  String get authorizationNote;

  Future<List<Track>> getPopularTracks({int limit = 20});

  Future<List<Track>> getRecommendedTracks({String? genre, int limit = 20});

  Future<List<MusicCollection>> getFeaturedPlaylists({int limit = 15});

  Future<List<Track>> getCollectionTracks(String collectionId, {int limit = 50});

  Future<List<Track>> getArtistTracks(String artistId, {int limit = 40});

  Future<SourceSearchResult> search(String query, {int limit = 7});

  Future<List<Track>> searchTracks(String query, {int limit = 7});

  Future<List<Artist>> searchArtists(String query, {int limit = 15});

  Future<List<MusicCollection>> searchCollections(String query, {int limit = 15});

  /// Resolves a fresh, authorized, directly playable audio URL for [track].
  /// Metadata-only sources throw [ContentRestrictedException] instead of
  /// extracting protected streams.
  Future<ResolvedAudioUrl> resolveStreamUrl(Track track);

  /// Resolves a fresh, audio-only URL suitable for offline download of [track].
  /// Sources that do not support downloads throw [ContentRestrictedException].
  Future<ResolvedAudioUrl> resolveDownloadUrl(Track track) async {
    throw const ContentRestrictedException();
  }
}
