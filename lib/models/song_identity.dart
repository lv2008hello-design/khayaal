import 'track.dart';

String _clean(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String songIdentity(Track track) {
  final title = _clean(track.title);
  final artist = _clean(track.artistName);
  if (title.isEmpty || artist.isEmpty || artist == 'on this device' ||
      artist == 'unknown artist') return track.uniqueKey;
  return '${title.length}:$title:$artist';
}

List<Track> uniqueHistory(Iterable<Track> newestFirst) {
  final ids = <String>{};
  final songs = <String>{};
  return newestFirst.where((track) {
    final id = track.youtubeVideoId ?? track.uniqueKey;
    final freshId = ids.add(id);
    final freshSong = songs.add(songIdentity(track));
    return freshId && freshSong;
  }).take(100).toList();
}
