import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/models/track.dart';
import 'package:music_app/services/related_songs.dart';

Track song(String id, String title,
        {int seconds = 240, String source = 'newpipe'}) =>
    Track(
      id: id,
      sourceId: source,
      title: title,
      artistName: 'Artist',
      duration: Duration(seconds: seconds),
    );

void main() {
  test('a short title does not swallow a longer one', () {
    expect(
      RelatedSongs.sameSong(
          song('a', 'Dil', seconds: 200), song('b', 'Dil Diyan Gallan')),
      isFalse,
    );
  });

  test('another upload of the same title is a duplicate', () {
    expect(
      RelatedSongs.sameSong(
          song('a', 'Kesariya'), song('b', 'Kesariya (Lyrics)', seconds: 300)),
      isTrue,
    );
  });

  test('a saved related list scores higher than nothing', () {
    final a = song('a', 'One');
    final b = song('b', 'Two', source: 'other');
    final related = {
      a.uniqueKey: [b.uniqueKey]
    };
    expect(RelatedSongs.score(a, a.uniqueKey, b, b.uniqueKey, related),
        greaterThanOrEqualTo(4));
  });

  test('playlists are not topped up', () {
    expect(RelatedSongs.autoFills([song('a', 'One')]), isTrue);
    expect(
        RelatedSongs.autoFills([song('a', 'One'), song('b', 'Two')]), isFalse);
    expect(
        RelatedSongs.autoFills([
          song('a', 'One', source: 'offline'),
          song('b', 'Two', source: 'offline'),
        ]),
        isTrue);
  });
}
