part of 'offline_files.dart';

final recentAudio = RecentAudioCache();

/// Separate storage and job state. Only permanent files appear in Downloads.
class RecentAudioCache {
  RecentAudioCache({this.root, this.limit = 500000000, this.availableBytes});

  final Directory? root;
  final int limit;
  final Future<int> Function()? availableBytes;
  static const expiry = Duration(days: 7);
  static const reserve = 1000000000;
  final bytes = ValueNotifier<int>(0);
  final count = ValueNotifier<int>(0);
  final restricted = ValueNotifier<bool>(false);
  final _pending = <String, Future<void>>{};
  final _active = <OfflineDownloadStore>{};
  String? _running;
  int _epoch = 0;
  Future<void> _tail = Future.value();
  Future<void> _transfers = Future.value();
  late final _files = OfflineDownloadStore(directoryProvider: _directory);

  Future<Directory> _directory() async =>
      root ?? Directory('${(await getTemporaryDirectory()).path}/khayaal_recent_audio');

  static bool eligible(Duration value) =>
      value > Duration.zero && value <= const Duration(minutes: 10);

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _delete(File audio) async {
    if (await audio.exists()) await audio.delete();
    final metadata = File('${audio.path}.json');
    if (await metadata.exists()) await metadata.delete();
  }

  Future<void> _trim({int incoming = 0, bool clear = false}) async {
    final dir = await _files.directory();
    final cutoff = DateTime.now().subtract(expiry);
    final items = <({File file, FileStat stat})>[];
    var total = 0;
    await for (final item in dir.list(followLinks: false)) {
      if (item is! File || !await item.exists()) continue;
      if (clear) {
        await item.delete();
        continue;
      }
      if (item.path.endsWith('.json')) {
        if (!await File(item.path.substring(0, item.path.length - 5)).exists()) {
          await item.delete();
        }
        continue;
      }
      final stat = await item.stat();
      if (stat.size <= 0 || stat.modified.isBefore(cutoff) ||
          !await File('${item.path}.json').exists()) {
        await _delete(item);
        continue;
      }
      items.add((file: item, stat: stat));
      total += stat.size;
    }
    items.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    for (final entry in items) {
      if (total + incoming <= limit) break;
      await _delete(entry.file);
      total -= entry.stat.size;
    }
    await _files.refresh();
    bytes.value = total;
    count.value = _files.saved.length;
  }

  Future<void> maintain({bool clear = false}) async {
    if (kIsWeb) return;
    if (clear) {
      _epoch++;
      for (final store in _active) {
        for (final job in store.jobs.values.toList()) {
          store.cancel(job);
        }
      }
    }
    await _serial(() async {
      final folder = await _files.directory();
      await for (final item in folder.list(followLinks: false)) {
        if (item is Directory && item.uri.pathSegments.where((s) => s.isNotEmpty)
            .last.startsWith('stage-') && _active.isEmpty) {
          await item.delete(recursive: true);
        }
      }
      await _trim(clear: clear);
    });
  }

  Future<File?> _valid(Track track) async {
    final local = await _files.findCompleteLocalTrack(track);
    if (local == null) return null;
    final file = File.fromUri(Uri.parse(local.id));
    if (!eligible(local.duration) ||
        DateTime.now().difference(await file.lastModified()) >= expiry) {
      await _delete(file);
      await _trim();
      return null;
    }
    return file;
  }

  Future<Uri?> replay(Track track) async {
    if (kIsWeb || !eligible(track.duration)) return null;
    try {
      return await _serial<Uri?>(() async {
        final file = await _valid(track);
        if (file == null) return null;
        await file.setLastModified(DateTime.now());
        return file.uri;
      });
    } catch (_) {
      return null;
    }
  }

  Future<void> discard(Track track) => _serial(() async {
    final file = await _valid(track);
    if (file != null) await _delete(file);
    await _trim();
  });

  Future<void> remember(
    Track track,
    OfflineDownloadStore permanent, {
    Future<ResolvedAudioUrl> Function(Track track)? resolve,
  }) {
    final inCatalog = downloadUri(track) != null;
    if (kIsWeb || !eligible(track.duration) || (!inCatalog && resolve == null)) {
      return Future.value();
    }
    final key = track.uniqueKey;
    final epoch = _epoch;
    return _pending.putIfAbsent(key, () {
      final task = _transfers.then((_) async {
        if (epoch != _epoch || permanent.jobs.containsKey(key) ||
            await permanent.findCompleteLocalTrack(track) != null ||
            await replay(track) != null) return;
        final free = availableBytes != null ? await availableBytes!() :
            await const MethodChannel('khayaal/storage').invokeMethod<int>('availableBytes') ?? 0;
        final allowance = math.min(limit, math.min(100 * 1024 * 1024, free - reserve));
        restricted.value = allowance <= 0;
        if (allowance <= 0 || epoch != _epoch) return;
        final folder = await _files.directory();
        if (permanent.jobs.containsKey(key) || epoch != _epoch) return;
        _running = key;
        final stage = await folder.createTemp('stage-');
        final worker = OfflineDownloadStore(directoryProvider: () async => stage,
            maxFileSizeBytes: allowance);
        _active.add(worker);
        try {
          if (epoch != _epoch) return;
          final failure = await worker.save(track,
              resolveDownload: inCatalog ? null : resolve);
          if (failure != null) {
            debugPrint('Temporary audio not saved: $failure');
            return;
          }
          final saved = await worker.findCompleteLocalTrack(track);
          if (saved == null || epoch != _epoch) return;
          final file = File.fromUri(Uri.parse(saved.id));
          final probe = ja.AudioPlayer(handleAudioSessionActivation: false,
              handleInterruptions: false);
          try {
            final duration = await probe.setFilePath(file.path)
                .timeout(const Duration(seconds: 20));
            if (duration == null || !eligible(duration)) return;
          } finally {
            await probe.dispose();
          }
          await _serial(() async {
            if (epoch != _epoch || permanent.saved.containsKey(key)) return;
            final length = await file.length();
            if (length <= 0 || length > limit) return;
            await _trim(incoming: length);
            if (epoch != _epoch) return;
            final target = '${folder.path}/${file.uri.pathSegments.last}';
            await File('${file.path}.json').rename('$target.json');
            await file.rename(target);
            await _trim();
          });
        } finally {
          _active.remove(worker);
          worker.dispose();
          if (await stage.exists()) await stage.delete(recursive: true);
        }
      }).catchError((Object e) {
        debugPrint('Temporary audio unavailable: ${e.runtimeType}');
      }).whenComplete(() {
        if (_running == key) _running = null;
        _pending.remove(key);
      });
      _transfers = task;
      return task;
    });
  }

  Future<bool> promote(Track track, OfflineDownloadStore destination,
      DownloadJob job) async {
    if (kIsWeb || !eligible(track.duration)) return false;
    try {
      final pending = _pending[track.uniqueKey];
      if (pending != null && _running == track.uniqueKey) await pending;
      return await _serial(() async {
        if (job.cancelled) return false;
        final file = await _valid(track);
        if (file == null) return false;
        final folder = await destination.directory();
        final ext = file.path.split('.').last;
        final target = '${folder.path}/${DateTime.now().microsecondsSinceEpoch}_track.$ext';
        final metadata = File('$target.json');
        final sourceMeta = File('${file.path}.json');
        await sourceMeta.copy(metadata.path);
        try {
          if (job.cancelled) {
            await metadata.delete();
            return false;
          }
          // Both private directories are on the same Android app volume.
          await file.rename(target);
        } catch (_) {
          if (await metadata.exists()) await metadata.delete();
          rethrow;
        }
        try {
          await sourceMeta.delete();
          await _trim();
        } catch (_) {
          // The permanent file is already committed. Never fetch it twice.
        }
        return true;
      });
    } catch (_) {
      return false;
    }
  }
}
