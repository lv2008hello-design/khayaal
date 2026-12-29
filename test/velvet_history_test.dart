import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/controllers/library_controller.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Local history deduplicates, persists and clears independently', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.create();
    final lib = LibraryController(storage);
    for (var i = 0; i < 102; i++) {
      await lib.rememberQuery('Song $i');
      await lib.rememberPlay(Track(id: '$i', sourceId: 'device',
          title: 'Song $i', artistName: 'Device'));
    }
    await lib.rememberQuery(' song 20 ');
    await lib.rememberPlay(lib.recent.last);
    final restored = LibraryController(storage);
    expect(restored.queries.length, 20);
    expect(restored.queries.first, 'song 20');
    expect(restored.recent.length, 100);
    expect(restored.recent.first.id, '2');
    await restored.removeQuery();
    expect(LibraryController(storage).queries, isEmpty);
    expect(LibraryController(storage).recent, hasLength(100));
    await restored.removePlay();
    expect(LibraryController(storage).recent, isEmpty);
  });
}
