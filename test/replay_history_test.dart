import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/models/song_identity.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/widgets/offline_files.dart';

void main() {
  test('Only positive durations up to and including ten minutes qualify', () {
    expect(RecentAudioCache.eligible(Duration.zero), isFalse);
    expect(RecentAudioCache.eligible(const Duration(minutes: 10)), isTrue);
    expect(RecentAudioCache.eligible(
        const Duration(minutes: 10, milliseconds: 1)), isFalse);
  });

  test('History keeps the newest 100 unique songs', () {
    final songs = List.generate(105, (i) => Track(id: '$i', sourceId: 'catalog',
        title: 'Song $i', artistName: 'Artist'));
    final history = uniqueHistory([songs.last, ...songs]);
    expect(history, hasLength(100));
    expect(history.first.id, '104');
    expect(history.last.id, '98');
  });

  group('Temporary audio', () {
    late Directory root;
    late Directory temp;
    late RecentAudioCache cache;
    late OfflineDownloadStore permanent;

    Track track(String id) => Track(id: id, title: id, sourceId: 'catalog',
        artistName: 'Artist', duration: const Duration(minutes: 3));

    Future<File> fixture(String id, int age, {int size = 3}) async {
      final file = File('${temp.path}/${id}_track.mp3');
      await file.writeAsBytes([1, 2, 3]);
      await File('${file.path}.json').writeAsString(jsonEncode({
        'key': track(id).uniqueKey, 'size': size, 'title': id,
        'artist': 'Artist', 'durationMs': track(id).duration.inMilliseconds,
      }));
      await file.setLastModified(DateTime.now().subtract(Duration(days: age)));
      return file;
    }

    setUp(() async {
      root = await Directory.systemTemp.createTemp('khayaal-recent-');
      temp = await Directory('${root.path}/recent').create();
      cache = RecentAudioCache(root: temp, limit: 6);
      permanent = OfflineDownloadStore(
          directoryProvider: () async => Directory('${root.path}/downloads'));
    });
    tearDown(() async {
      permanent.dispose();
      await root.delete(recursive: true);
    });

    test('expiry and oldest-first eviction survive restart', () async {
      final expired = await fixture('old', 8);
      final oldest = await fixture('first', 5);
      await fixture('second', 3);
      await fixture('third', 1);
      await cache.maintain();
      expect(await expired.exists(), isFalse);
      expect(await oldest.exists(), isFalse);
      expect(cache.bytes.value, 6);
      expect(cache.count.value, 2);
      expect(await cache.replay(track('second')), isNotNull);
      await fixture('fourth', 0);
      final reopened = RecentAudioCache(root: temp, limit: 6);
      await reopened.maintain();
      expect(await reopened.replay(track('third')), isNull);
      expect(await reopened.replay(track('second')), isNotNull);
    });

    test('hidden until promotion, then survives manual cleanup', () async {
      final source = await fixture('one', 1);
      final song = track('one');
      await cache.maintain();
      expect(await permanent.findCompleteLocalTrack(song), isNull);
      expect(permanent.saved, isEmpty);
      expect(await cache.replay(song), source.uri);
      expect(await cache.promote(song, permanent, DownloadJob(song)), isTrue);
      await permanent.refresh();
      await cache.maintain(clear: true);
      expect(cache.count.value, 0);
      expect(source.existsSync(), isFalse);
      final saved = await permanent.findCompleteLocalTrack(song);
      expect(saved, isNotNull);
      expect(await File.fromUri(Uri.parse(saved!.id)).readAsBytes(), [1, 2, 3]);
      expect(await cache.promote(song, permanent, DownloadJob(song)), isFalse);
    });

    test('incomplete files and cancelled promotions are never published', () async {
      await fixture('broken', 1, size: 4);
      await fixture('good', 1);
      await cache.maintain();
      expect(await cache.replay(track('broken')), isNull);
      final good = track('good');
      expect(await cache.promote(good, permanent,
          DownloadJob(good)..cancelled = true), isFalse);
      expect(await cache.replay(good), isNotNull);
      await permanent.refresh();
      expect(permanent.saved, isEmpty);
    });
  });
}
