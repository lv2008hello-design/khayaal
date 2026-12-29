import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/errors/app_exceptions.dart';
import '../models/track.dart';
import '../services/audio_sources/audio_source_registry.dart';
import '../services/network_service.dart';

/// Handles debounced YouTube search via NewPipeExtractor with history managed by the UI.
///
/// Strictly displays ONLY the top [topSongLimit] (7) deduplicated results.
class MusicSearchController extends ChangeNotifier {
  MusicSearchController({
    required AudioSourceRegistry sourceRegistry,
    required NetworkService networkService,
  })  : _sourceRegistry = sourceRegistry,
        _networkService = networkService;

  static const int topSongLimit = 7;

  final AudioSourceRegistry _sourceRegistry;
  final NetworkService _networkService;

  Timer? _debounce;
  int _requestId = 0;

  String _query = '';
  bool _isLoading = false;
  bool _hasSearched = false;
  String? _errorMessage;
  List<Track> _tracks = [];

  String get query => _query;
  bool get isLoading => _isLoading;
  bool get hasSearched => _hasSearched;
  String? get errorMessage => _errorMessage;
  List<Track> get tracks => List.unmodifiable(_tracks);

  bool get isEmptyResult =>
      _hasSearched && !_isLoading && _errorMessage == null && _tracks.isEmpty;

  void onQueryChanged(String value) {
    _requestId++;
    _query = value;
    _debounce?.cancel();

    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _requestId++;
      _isLoading = false;
      _hasSearched = false;
      _errorMessage = null;
      _tracks = [];
      notifyListeners();
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 450), () {
      search(trimmed);
    });
    notifyListeners();
  }

  Future<void> search(String rawQuery) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return;

    _query = trimmed;
    _debounce?.cancel();
    final reqId = ++_requestId;

    _isLoading = true;
    _errorMessage = null;
    _hasSearched = true;
    notifyListeners();

    final online = await _networkService.checkOnline();
    if (!online) {
      if (reqId != _requestId) return;
      _isLoading = false;
      _errorMessage = const NoInternetException().userMessage;
      notifyListeners();
      return;
    }

    try {
      final result = await _sourceRegistry.search(
        trimmed,
        limit: topSongLimit,
      );
      if (reqId != _requestId) return;

      _tracks = _deduplicateAndCapTracks(result.tracks, topSongLimit);
      _errorMessage = null;
    } catch (e) {
      if (reqId != _requestId) return;
      _errorMessage = mapToAppException(e).userMessage;
      _tracks = [];
    } finally {
      if (reqId == _requestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void clear() {
    _debounce?.cancel();
    _requestId++;
    _query = '';
    _isLoading = false;
    _hasSearched = false;
    _errorMessage = null;
    _tracks = [];
    notifyListeners();
  }

  static List<Track> _deduplicateAndCapTracks(List<Track> input, int limit) {
    final seenIds = <String>{};
    final seenTitleArtist = <String>{};
    final out = <Track>[];

    for (final track in input) {
      if (!seenIds.add(track.uniqueKey)) continue;

      final normalizedKey =
          '${track.title.trim().toLowerCase()}|${track.artistName.trim().toLowerCase()}';
      if (!seenTitleArtist.add(normalizedKey)) continue;

      out.add(track);
      if (out.length >= limit) break;
    }
    return out;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
