import 'package:flutter/foundation.dart';
import '../core/errors/app_exceptions.dart';
import '../models/music_collection.dart';
import '../models/track.dart';
import '../services/audio_sources/audio_source_registry.dart';
import '../services/network_service.dart';
import 'library_controller.dart';

/// Loads the Home screen music feed from the configured source.
class HomeController extends ChangeNotifier {
  HomeController({
    required AudioSourceRegistry sourceRegistry,
    required NetworkService networkService,
    required LibraryController libraryController,
  })  : _sourceRegistry = sourceRegistry,
        _networkService = networkService,
        _libraryController = libraryController;

  final AudioSourceRegistry _sourceRegistry;
  final NetworkService _networkService;
  final LibraryController _libraryController;

  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _errorMessage;

  List<Track> _popularTracks = [];
  List<Track> _recommendedTracks = [];
  List<MusicCollection> _featuredPlaylists = [];

  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  String? get errorMessage => _errorMessage;
  bool get isEmpty =>
      _popularTracks.isEmpty &&
      _recommendedTracks.isEmpty &&
      _featuredPlaylists.isEmpty;

  List<Track> get popularTracks => List.unmodifiable(_popularTracks);
  List<Track> get recommendedTracks => List.unmodifiable(_recommendedTracks);
  List<MusicCollection> get featuredPlaylists =>
      List.unmodifiable(_featuredPlaylists);

  String get activeSourceName {
    try {
      final source = _sourceRegistry.browseSource;
      return source.id == 'newpipe' || source.id == 'youtube'
          ? 'Online music'
          : source.displayName;
    } catch (_) {
      return 'Online music';
    }
  }

  Future<void> load({bool refresh = false}) async {
    if (_isLoading) return;
    if (_hasLoaded && !refresh) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final isOnline = await _networkService.checkOnline();
    if (!isOnline) {
      _isLoading = false;
      _errorMessage = const NoInternetException().userMessage;
      notifyListeners();
      return;
    }

    try {
      final preferredGenre = _libraryController.preferredGenre;
      final popular = await _sourceRegistry.getPopularTracks(limit: 7);
      final recommended = await _sourceRegistry.getRecommendedTracks(
        genre: preferredGenre,
        limit: 7,
      );
      final playlists = await _sourceRegistry.getFeaturedPlaylists(limit: 10);

      _popularTracks = popular;
      _recommendedTracks = recommended;
      _featuredPlaylists = playlists;
      _hasLoaded = true;
      _errorMessage = null;
    } catch (e) {
      _errorMessage = mapToAppException(e).userMessage;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
