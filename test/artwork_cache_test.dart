import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/services/artwork_cache.dart';

void main() {
  late Directory root;
  late Directory art;
  late int free;
  ArtworkCache open() => ArtworkCache(
    directory: art, freeSpace: () async => free, limit: 10,
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('khayaal_test_');
    art = Directory('${root.path}/art');
    free = ArtworkCache.reserve + 100;
  });
  tearDown(() async { await root.delete(recursive: true); });

  test('Keep played artwork over a less-used cover at the cap', () async {
    final cache = open();
    await cache.store('played', Uint8List(5));
    await cache.markPlayed('played');
    await cache.store('rare', Uint8List(5));
    await cache.store('new', Uint8List(4));
    expect(cache.size.value, 9);
    expect(art.listSync().any((file) => file.path.endsWith('.1.art')), isTrue);
    expect((await cache.load('played')).length, 5);
  });

  test('Startup expires unused entries and manual cleanup leaves downloads intact', () async {
    final cache = open();
    final song = await File('${root.path}/song.mp3').writeAsBytes([1, 2]);
    await cache.store('stale', Uint8List(3));
    await File(art.listSync().single.path).setLastModified(
        DateTime.now().subtract(const Duration(days: 8)));
    await cache.store('new', Uint8List(4));
    final reopened = open();
    await reopened.maintain();
    expect(reopened.size.value, 4);
    await reopened.maintain(clear: true);
    expect(art.listSync(), isEmpty);
    expect(await song.readAsBytes(), [1, 2]);
  });

  test('Low space pauses new writes and recovers', () async {
    final cache = open();
    free = ArtworkCache.reserve;
    await cache.store('cover', Uint8List(5));
    expect(cache.restricted.value, isTrue);
    expect(cache.size.value, 0);
    free += 100;
    await cache.store('cover', Uint8List(5));
    expect(cache.restricted.value, isFalse);
    expect(cache.size.value, 5);
  });
}
