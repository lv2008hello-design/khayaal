import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/music_collection.dart';
import '../models/track.dart';

/// Local persistence for library data and user preferences.
///
/// History is kept locally and can be cleared separately.
class StorageService {
  StorageService(this._prefs);

  static const String _likedTracksKey = 'liked_tracks_v1';
  static const String _userPlaylistsKey = 'user_playlists_v1';
  static const String _savedAlbumsKey = 'saved_albums_v1';
  static const String _volumeKey = 'player_volume_v1';
  static const String _shuffleKey = 'player_shuffle_v1';
  static const String _repeatModeKey = 'player_repeat_mode_v1';
  static const String _preferredGenreKey = 'preferred_genre_v1';
  static const String _selectedSourceKey = 'selected_audio_source_v1';

  // Legacy history keys removed in Velvet — purged on startup if present.
  static const List<String> _legacyHistoryKeys = [
    'recently_played_v1',
    'recent_searches_v1',
  ];

  final SharedPreferences _prefs;

  static Future<StorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    for (final legacyKey in _legacyHistoryKeys) {
      if (prefs.containsKey(legacyKey)) {
        await prefs.remove(legacyKey);
      }
    }
    return StorageService(prefs);
  }

  List<String> loadQueries() => _prefs.getStringList('queries_v2') ?? [];
  List<Track> loadRecent() => _loadTrackList('played_v2');
  Future<void> saveQueries(List<String> values) async {
    await _prefs.setStringList('queries_v2', values);
  }
  Future<void> saveRecent(List<Track> values) =>
      _saveTrackList('played_v2', values);

  List<Track> loadLikedTracks() => _loadTrackList(_likedTracksKey);
  Future<void> saveLikedTracks(List<Track> tracks) =>
      _saveTrackList(_likedTracksKey, tracks);

  List<MusicCollection> loadUserPlaylists() =>
      _loadCollectionList(_userPlaylistsKey);
  Future<void> saveUserPlaylists(List<MusicCollection> playlists) =>
      _saveCollectionList(_userPlaylistsKey, playlists);

  List<MusicCollection> loadSavedAlbums() =>
      _loadCollectionList(_savedAlbumsKey);
  Future<void> saveSavedAlbums(List<MusicCollection> albums) =>
      _saveCollectionList(_savedAlbumsKey, albums);

  double loadVolume() => (_prefs.getDouble(_volumeKey) ?? 1.0).clamp(0.0, 1.0);
  Future<void> saveVolume(double volume) =>
      _prefs.setDouble(_volumeKey, volume.clamp(0.0, 1.0));

  bool loadShuffle() => _prefs.getBool(_shuffleKey) ?? false;
  Future<void> saveShuffle(bool enabled) => _prefs.setBool(_shuffleKey, enabled);

  /// 0 = off, 1 = all, 2 = one
  int loadRepeatModeIndex() => (_prefs.getInt(_repeatModeKey) ?? 0).clamp(0, 2);
  Future<void> saveRepeatModeIndex(int index) =>
      _prefs.setInt(_repeatModeKey, index.clamp(0, 2));

  String? loadPreferredGenre() => _prefs.getString(_preferredGenreKey);
  Future<void> savePreferredGenre(String? genre) async {
    if (genre == null || genre.trim().isEmpty) {
      await _prefs.remove(_preferredGenreKey);
    } else {
      await _prefs.setString(_preferredGenreKey, genre.trim());
    }
  }

  String? loadSelectedSourceId() => _prefs.getString(_selectedSourceKey);
  Future<void> saveSelectedSourceId(String? sourceId) async {
    if (sourceId == null || sourceId.trim().isEmpty) {
      await _prefs.remove(_selectedSourceKey);
    } else {
      await _prefs.setString(_selectedSourceKey, sourceId.trim());
    }
  }

  List<Track> _loadTrackList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((e) => Track.fromJson(Map<String, dynamic>.from(e)))
          .where((t) => t.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveTrackList(String key, List<Track> tracks) async {
    final encoded = jsonEncode(tracks.map((t) => t.toJson()).toList());
    await _prefs.setString(key, encoded);
  }

  List<MusicCollection> _loadCollectionList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((e) => MusicCollection.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveCollectionList(
    String key,
    List<MusicCollection> collections,
  ) async {
    final encoded = jsonEncode(collections.map((c) => c.toJson()).toList());
    await _prefs.setString(key, encoded);
  }
}
