import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

/// Remembers related lists and ranks saved songs against the current one.
class RelatedSongs {
  static const _key = 'related_songs_v1';
  static const _maxEntries = 200;

  Future<Map<String, List<String>>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = jsonDecode(prefs.getString(_key) ?? '{}') as Map;
      return data.map((k, v) => MapEntry(k as String, List<String>.from(v as List)));
    } catch (_) {
      return {};
    }
  }

  Future<void> save(String seedKey, List<Track> related) async {
    if (related.isEmpty) return;
    final all = await load();
    all.remove(seedKey);
    all[seedKey] = related.map((t) => t.uniqueKey).toList();
    while (all.length > _maxEntries) {
      all.remove(all.keys.first);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(all));
  }

  static final _moods = <String, RegExp>{
    'sad': RegExp(r'\b(sad|broken|breakup|dard|bewafa|alone|judai|tanha)\b'),
    'romantic': RegExp(r'\b(love|romantic|pyaar|pyar|ishq|mohabbat|dil)\b'),
    'party': RegExp(r'\b(party|dance|dj|club|bhangra)\b'),
    'chill': RegExp(r'\b(lofi|chill|slowed|reverb|relax|acoustic)\b'),
    'devotional': RegExp(r'\b(bhajan|aarti|mantra|chalisa|shiv|krishna)\b'),
  };

  static Set<String> moods(String title) {
    final text = title.toLowerCase();
    return {
      for (final entry in _moods.entries)
        if (entry.value.hasMatch(text)) entry.key,
    };
  }

  static final _noise = RegExp(
      r'\b(official|video|audio|lyrics?|lyrical|song|full|hd|4k|slowed|reverb|lofi|remix)\b');

  static Set<String> _words(String title) => title
      .toLowerCase()
      .split(RegExp(r'[|(\[]'))
      .first
      .replaceAll(_noise, ' ')
      .split(RegExp(r'[\s\-:,.!?"\x27]+'))
      .where((w) => w.isNotEmpty)
      .toSet();

  /// Only a single song or a list of downloads is topped up automatically.
  /// Playlists and other lists stop at their last song.
  static bool autoFills(List<Track> queue) =>
      queue.length <= 1 || queue.every((t) => t.sourceId == 'offline');

  /// Treats other uploads of a song as the same song.
  static bool sameSong(Track a, Track b) {
    if (a.uniqueKey == b.uniqueKey) return true;
    final x = _words(a.title);
    final y = _words(b.title);
    if (x.isEmpty || y.isEmpty) return false;
    final shared = x.intersection(y).length;
    if (shared == x.length && shared == y.length) return true;
    // A partly matching title ("Dil", "Dil Diyan Gallan") is not enough.
    final closeLength = a.duration > Duration.zero &&
        b.duration > Duration.zero &&
        (a.duration - b.duration).inSeconds.abs() <= 5;
    return closeLength && shared / min(x.length, y.length) >= 0.75;
  }

  /// Higher means a better match; 0 means nothing in common.
  static int score(Track seed, String seedKey, Track other, String otherKey,
      Map<String, List<String>> related) {
    var score = 0;
    if ((related[seedKey]?.contains(otherKey) ?? false) ||
        (related[otherKey]?.contains(seedKey) ?? false)) {
      score += 4;
    }
    if (moods(seed.title).intersection(moods(other.title)).isNotEmpty) {
      score += 2;
    }
    if (seed.artistName == other.artistName &&
        seed.artistName != 'Saved in Velvet') {
      score += 1;
    }
    return score;
  }
}
