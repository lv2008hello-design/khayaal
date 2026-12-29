import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart' show DefaultCacheManager;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final artworkCache = ArtworkCache();

class ArtworkCache {
  ArtworkCache({this.directory, this.freeSpace, this.limit = 500000000});

  final Directory? directory;
  final Future<int> Function()? freeSpace;
  final int limit;
  static const reserve = 1000000000;
  static const expiry = Duration(days: 7);
  static const channel = MethodChannel('khayaal/storage');
  final size = ValueNotifier<int>(0);
  final restricted = ValueNotifier<bool>(false);
  final _requests = <String, Future<Uint8List>>{};
  final _entries = <String, _Entry>{};
  Future<void> _tail = Future.value();
  Directory? _root;
  int _generation = 0;

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _tail.then((_) => work());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  String _id(String url) => sha256.convert(utf8.encode(url)).toString();

  Future<void> _open() async {
    if (_root != null) return;
    final root = directory ?? Directory('${(await getTemporaryDirectory()).path}/khayaal_art_v1');
    await root.create(recursive: true);
    final pattern = RegExp(r'^([0-9a-f]{64})\.([0-9]+)\.(?:art|mp3|m4a|ogg|webm|flac)$');
    _entries.clear();
    size.value = 0;
    await for (final item in root.list(followLinks: false)) {
      if (item is! File) continue;
      final name = item.uri.pathSegments.last;
      final match = pattern.firstMatch(name);
      if (match == null) {
        if (RegExp(r'^[0-9a-f]{64}\.(?:part|pending\.(?:mp3|m4a|ogg|webm|flac))$').hasMatch(name)) await item.delete();
        continue;
      }
      // Remove obsolete mixed-cache audio during the storage migration.
      if (!name.endsWith('.art')) {
        await item.delete();
        continue;
      }
      final stat = await item.stat();
      if (stat.type != FileSystemEntityType.file) continue;
      final id = match[1]!;
      _entries[id] = _Entry(item, stat.size, stat.modified, int.parse(match[2]!));
      size.value += stat.size;
    }
    _root = root;
  }

  Future<bool> _low(int incoming) async {
    try {
      final bytes = freeSpace != null ? await freeSpace!() :
          await channel.invokeMethod<int>('availableBytes') ?? 0;
      restricted.value = bytes < reserve + incoming;
    } catch (_) {
      restricted.value = true;
    }
    return restricted.value;
  }

  Future<void> _trim(int incoming, {bool clear = false}) async {
    final cutoff = DateTime.now().subtract(expiry);
    final items = _entries.entries.toList();
    if (!clear && size.value + incoming > limit) {
      items.sort((a, b) {
        final expired = a.value.used.isBefore(cutoff);
        if (expired != b.value.used.isBefore(cutoff)) return expired ? -1 : 1;
        final score = a.value.plays.compareTo(b.value.plays);
        return score == 0 ? a.value.used.compareTo(b.value.used) : score;
      });
    }
    for (final pair in items) {
      final entry = pair.value;
      if (!clear && !entry.used.isBefore(cutoff) && size.value + incoming <= limit) continue;
      if (await entry.file.exists()) await entry.file.delete();
      _entries.remove(pair.key);
      size.value -= entry.bytes;
    }
  }

  Future<void> maintain({bool clear = false}) async {
    if (kIsWeb) return;
    if (clear) _generation++;
    await _serial(() async {
      await _open();
      await _trim(0, clear: clear);
      await _low(0);
      if (directory == null) {
        final prefs = await SharedPreferences.getInstance();
        if (clear || prefs.getBool('art_cache_migrated_v1') != true) {
          await DefaultCacheManager().emptyCache();
          await prefs.setBool('art_cache_migrated_v1', true);
        }
      }
    });
  }

  Future<void> markPlayed(String? url) async {
    if (url == null || kIsWeb) return;
    try {
      await _serial(() async {
        await _open();
        final id = _id(url);
        final entry = _entries[id];
        if (entry == null) return;
        final plays = entry.plays + 1;
        entry.file = await entry.file.rename('${_root!.path}/$id.$plays.art');
        entry.plays = plays;
        entry.used = DateTime.now();
        await entry.file.setLastModified(entry.used);
      });
    } on Exception { /* Cache failures must not interfere with playback. */ }
  }

  Future<Uint8List> load(String url) => _requests.putIfAbsent(url,
      () => _load(url).whenComplete(() { _requests.remove(url); }));

  Future<Uint8List> _load(String url) async {
    final generation = _generation;
    final id = _id(url);
    try {
      final hit = await _serial<Uint8List?>(() async {
        await _open();
        final entry = _entries[id];
        if (entry == null) return null;
        if (!await entry.file.exists() ||
            DateTime.now().difference(entry.used) >= expiry) {
          if (await entry.file.exists()) await entry.file.delete();
          _entries.remove(id);
          size.value -= entry.bytes;
          return null;
        }
        entry.used = DateTime.now();
        await entry.file.setLastModified(entry.used);
        return entry.file.readAsBytes();
      });
      if (hit != null) return hit;
    } on Exception { /* Fall back to memory. */ }
    final uri = Uri.parse(url);
    final data = await NetworkAssetBundle(uri).load('').timeout(const Duration(seconds: 20));
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (generation == _generation) {
      try { await store(url, bytes, generation: generation); } on Exception { /* Display in memory. */ }
    }
    return bytes;
  }

  @visibleForTesting
  Future<void> store(String url, Uint8List bytes, {int? generation}) => _serial(() async {
    if (generation != null && generation != _generation) return;
    final id = _id(url);
    await _open();
    if (_entries.containsKey(id) || bytes.isEmpty || bytes.length > limit ||
        await _low(bytes.length)) return;
    if (size.value + bytes.length > limit) await _trim(bytes.length);
    final temp = File('${_root!.path}/$id.part');
    try {
      await temp.writeAsBytes(bytes);
      final file = await temp.rename('${_root!.path}/$id.0.art');
      _entries[id] = _Entry(file, bytes.length, DateTime.now(), 0);
      size.value += bytes.length;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  });
}

class _Entry {
  _Entry(this.file, this.bytes, this.used, this.plays);
  File file;
  final int bytes;
  DateTime used;
  int plays;
}
