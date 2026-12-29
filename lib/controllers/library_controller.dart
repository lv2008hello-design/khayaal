import '../models/song_identity.dart';
import 'package:flutter/foundation.dart';
import '../models/music_collection.dart';
import '../models/track.dart';
import '../services/storage_service.dart';

/// Manages liked songs, user playlists, saved albums, and user preferences.
///
/// Stores a bounded list of searches and successful plays.
class LibraryController extends ChangeNotifier {
  LibraryController(this._storage, {this.demo = false}) {
    queries = demo ? [] : _storage.loadQueries();
    recent = demo ? [] : uniqueHistory(_storage.loadRecent());
    _likedTracks = _storage.loadLikedTracks();
    _likedKeys = _likedTracks.map((t) => t.uniqueKey).toSet();
    _userPlaylists = _storage.loadUserPlaylists();
    _savedAlbums = _storage.loadSavedAlbums();
    _preferredGenre = _storage.loadPreferredGenre();
    _selectedSourceId = _storage.loadSelectedSourceId();
  }

  final bool demo;
  late List<String> queries;
  late List<Track> recent;

  Future<void> rememberQuery(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) return;
    queries = [q, ...queries.where((v) => v.toLowerCase() != q.toLowerCase())]
        .take(20).toList();
    notifyListeners();
    if (!demo) await _storage.saveQueries(queries);
  }

  Future<void> removeQuery([String? value]) async {
    queries = value == null ? [] : queries.where((v) => v != value).toList();
    notifyListeners();
    if (!demo) await _storage.saveQueries(queries);
  }

  Future<void> rememberPlay(Track track) async {
    recent = uniqueHistory([track, ...recent]);
    notifyListeners();
    if (!demo) await _storage.saveRecent(recent);
  }

  Future<void> removePlay([Track? track]) async {
    recent = track == null ? [] :
        recent.where((t) => t.uniqueKey != track.uniqueKey).toList();
    notifyListeners();
    if (!demo) await _storage.saveRecent(recent);
  }

  final StorageService _storage;

  late List<Track> _likedTracks;
  late Set<String> _likedKeys;
  late List<MusicCollection> _userPlaylists;
  late List<MusicCollection> _savedAlbums;
  String? _preferredGenre;
  String? _selectedSourceId;

  List<Track> get likedTracks => List.unmodifiable(_likedTracks);
  List<MusicCollection> get userPlaylists => List.unmodifiable(_userPlaylists);
  List<MusicCollection> get savedAlbums => List.unmodifiable(_savedAlbums);
  String? get preferredGenre => _preferredGenre;
  String? get selectedSourceId => _selectedSourceId;

  bool isLiked(Track track) => _likedKeys.contains(track.uniqueKey);

  bool isAlbumSaved(MusicCollection collection) =>
      _savedAlbums.any((a) => a.uniqueKey == collection.uniqueKey);

  Future<void> toggleLike(Track track) async {
    final idx = _likedTracks.indexWhere((t) => t.uniqueKey == track.uniqueKey);
    if (idx >= 0) {
      _likedTracks.removeAt(idx);
    } else {
      _likedTracks.insert(0, track.copyWith(initialStreamUrl: null));
    }
    _likedKeys = _likedTracks.map((t) => t.uniqueKey).toSet();
    notifyListeners();
    await _storage.saveLikedTracks(_likedTracks);
  }

  Future<MusicCollection> createPlaylist({
    required String name,
    String? description,
  }) async {
    final cleanedName = name.trim();
    final playlist = MusicCollection(
      id: 'pl_${DateTime.now().microsecondsSinceEpoch}',
      sourceId: 'local',
      title: cleanedName.isEmpty ? 'My Playlist' : cleanedName,
      description:
          description?.trim().isEmpty == true ? null : description?.trim(),
      ownerName: 'You',
      isAlbum: false,
      isUserCreated: true,
      tracks: const [],
      trackCount: 0,
    );
    _userPlaylists.insert(0, playlist);
    notifyListeners();
    await _storage.saveUserPlaylists(_userPlaylists);
    return playlist;
  }

  Future<void> renamePlaylist(
    String playlistId,
    String newName, {
    String? description,
  }) async {
    final idx = _userPlaylists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final cleaned = newName.trim();
    if (cleaned.isEmpty) return;
    _userPlaylists[idx] = _userPlaylists[idx].copyWith(
      title: cleaned,
      description:
          description?.trim().isEmpty == true ? null : description?.trim(),
    );
    notifyListeners();
    await _storage.saveUserPlaylists(_userPlaylists);
  }

  Future<void> deletePlaylist(String playlistId) async {
    _userPlaylists.removeWhere((p) => p.id == playlistId);
    notifyListeners();
    await _storage.saveUserPlaylists(_userPlaylists);
  }

  Future<int> addDownloads(String playlistId, Iterable<Track> tracks) async {
    final playlist = getPlaylistById(playlistId);
    if (playlist == null) throw StateError('Playlist unavailable');
    final ids = playlist.tracks.map((t) => t.uniqueKey).toSet();
    final songs = playlist.tracks.map(songIdentity).toSet();
    final additions = tracks.where((t) =>
        ids.add(t.uniqueKey) && songs.add(songIdentity(t))).toList();
    if (additions.isEmpty) return 0;
    final updated = [...playlist.tracks, ...additions];
    final index = _userPlaylists.indexOf(playlist);
    final replacement = playlist.copyWith(
      tracks: updated, trackCount: updated.length,
      artworkUrl: playlist.artworkUrl ?? additions.first.artworkUrl,
    );
    _userPlaylists[index] = replacement;
    try {
      await _storage.saveUserPlaylists(_userPlaylists);
    } catch (_) {
      final current = _userPlaylists.indexOf(replacement);
      if (current >= 0 && identical(_userPlaylists[current], replacement)) {
        _userPlaylists[current] = playlist;
      }
      notifyListeners();
      rethrow;
    }
    notifyListeners();
    return additions.length;
  }

  /// Returns true if added, false if it was already in the playlist.
  Future<bool> addTrackToPlaylist(String playlistId, Track track) async {
    final idx = _userPlaylists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return false;
    final playlist = _userPlaylists[idx];
    if (playlist.tracks.any((t) => t.uniqueKey == track.uniqueKey)) {
      return false;
    }
    final updatedTracks = [
      ...playlist.tracks,
      track.copyWith(initialStreamUrl: null),
    ];
    _userPlaylists[idx] = playlist.copyWith(
      tracks: updatedTracks,
      trackCount: updatedTracks.length,
      artworkUrl: playlist.artworkUrl ?? track.artworkUrl,
    );
    notifyListeners();
    await _storage.saveUserPlaylists(_userPlaylists);
    return true;
  }

  Future<void> removeTrackFromPlaylist(String playlistId, Track track) async {
    final idx = _userPlaylists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final playlist = _userPlaylists[idx];
    final updatedTracks = playlist.tracks
        .where((t) => t.uniqueKey != track.uniqueKey)
        .toList();
    _userPlaylists[idx] = playlist.copyWith(
      tracks: updatedTracks,
      trackCount: updatedTracks.length,
    );
    notifyListeners();
    await _storage.saveUserPlaylists(_userPlaylists);
  }

  MusicCollection? getPlaylistById(String id) {
    for (final p in _userPlaylists) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> toggleSaveAlbum(MusicCollection collection) async {
    final idx =
        _savedAlbums.indexWhere((a) => a.uniqueKey == collection.uniqueKey);
    if (idx >= 0) {
      _savedAlbums.removeAt(idx);
    } else {
      _savedAlbums.insert(0, collection);
    }
    notifyListeners();
    await _storage.saveSavedAlbums(_savedAlbums);
  }

  Future<void> setPreferredGenre(String? genre) async {
    _preferredGenre = (genre == null || genre == 'All') ? null : genre;
    notifyListeners();
    await _storage.savePreferredGenre(_preferredGenre);
  }

  Future<void> setSelectedSourceId(String? sourceId) async {
    _selectedSourceId = sourceId;
    notifyListeners();
    await _storage.saveSelectedSourceId(sourceId);
  }
}
