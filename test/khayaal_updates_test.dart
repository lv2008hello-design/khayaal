import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/controllers/library_controller.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const original = Track(id: '1', sourceId: 'catalog',
      title: 'Blue Sky', artistName: 'Ada');
  const local = Track(id: 'file:///blue', sourceId: 'offline',
      title: ' blue  sky ', artistName: 'ADA');
  const other = Track(id: 'file:///other', sourceId: 'offline',
      title: 'Blue Sky', artistName: 'Bea');

  test('History keeps newest copy and distinct artists across restarts', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.create();
    final library = LibraryController(storage);
    for (final track in [original, other, local]) {
      await library.rememberPlay(track);
    }
    expect(LibraryController(storage).recent.map((t) => t.id), [local.id, other.id]);
  });

  test('Batch add skips duplicates and persists the playlist', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.create();
    final library = LibraryController(storage);
    final list = await library.createPlaylist(name: 'Favourites');
    expect(await library.addDownloads(list.id, [local, other, local]), 2);
    expect(await library.addDownloads(list.id, [other]), 0);
    expect(LibraryController(storage).getPlaylistById(list.id)!.tracks.length, 2);
  });
}
