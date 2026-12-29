import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../models/song_identity.dart';
import '../widgets/artwork_image.dart';
import '../widgets/offline_files.dart';

class DownloadPicker extends StatefulWidget {
  const DownloadPicker({super.key, required this.playlistId});
  final String playlistId;

  @override
  State<DownloadPicker> createState() => _DownloadPickerState();
}

class _DownloadPickerState extends State<DownloadPicker> {
  final selected = <String>{};
  String query = '';
  bool saving = false;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;
    return Scaffold(
      appBar: AppBar(title: const Text('Add songs')),
      body: SafeArea(child: FutureBuilder<void>(
        future: offlineDownloads.ready,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('Could not open Downloads.'));
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListenableBuilder(
            listenable: Listenable.merge([library, offlineDownloads]),
            builder: (context, _) {
              final playlist = library.getPlaylistById(widget.playlistId);
              if (playlist == null) return const Center(child: Text('Playlist unavailable'));
              final keys = playlist.tracks.map((t) => t.uniqueKey).toSet();
              final songs = playlist.tracks.map(songIdentity).toSet();
              final available = offlineDownloads.saved.entries.where((entry) =>
                  !keys.contains(entry.key) && !keys.contains(entry.value.uniqueKey) &&
                  songs.add(songIdentity(entry.value))).map((e) => e.value).toList();
              if (available.isEmpty) {
                return Center(child: Text(offlineDownloads.saved.isEmpty
                    ? 'No downloaded songs yet.' : 'All downloads are in this playlist.'));
              }
              final visible = available.where((t) =>
                  '${t.title} ${t.artistName}'.toLowerCase().contains(query)).toList();
              final chosen = available.where((t) => selected.contains(t.uniqueKey)).toList();
              final all = visible.isNotEmpty && visible.every((t) => selected.contains(t.uniqueKey));
              return Column(children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
                      hintText: 'Search Downloads'),
                    onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
                  )),
                Expanded(child: ListView.builder(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: visible.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      if (visible.isEmpty) return const ListTile(title: Text('No matching downloads'));
                      return CheckboxListTile(
                        title: Text(query.isEmpty ? 'Select all' : 'Select all matches'),
                        value: all,
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: saving ? null : (_) => setState(() {
                          final ids = visible.map((t) => t.uniqueKey);
                          if (all) { selected.removeAll(ids); } else { selected.addAll(ids); }
                        }),
                      );
                    }
                    final track = visible[index - 1];
                    return CheckboxListTile(
                      key: ValueKey(track.uniqueKey),
                      controlAffinity: ListTileControlAffinity.leading,
                      checkboxShape: const CircleBorder(),
                      secondary: ArtworkImage(imageUrl: track.artworkUrl, width: 44, height: 44),
                      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(track.artistName, maxLines: 1, overflow: TextOverflow.ellipsis),
                      value: selected.contains(track.uniqueKey),
                      onChanged: saving ? null : (value) => setState(() {
                        if (value == true) {
                          selected.add(track.uniqueKey);
                        } else {
                          selected.remove(track.uniqueKey);
                        }
                      }),
                    );
                  },
                )),
                Padding(padding: const EdgeInsets.all(12),
                  child: SizedBox(width: double.infinity, child: FilledButton(
                    onPressed: saving || chosen.isEmpty ? null : () async {
                      setState(() => saving = true);
                      try {
                        await library.addDownloads(widget.playlistId, chosen);
                        if (context.mounted && ModalRoute.isCurrentOf(context) == true) {
                          Navigator.pop(context);
                        }
                      } catch (_) {
                        if (mounted) setState(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Could not save playlist. Try again.')));
                        }
                      }
                    },
                    child: Text(saving ? 'Adding...' : 'Add (${chosen.length})'),
                  ))),
              ]);
            },
          );
        },
      )),
    );
  }
}
