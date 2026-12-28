import '../widgets/offline_files.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/app_scope.dart';
import '../models/track.dart';
import '../widgets/track_tile.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen>
    with AutomaticKeepAliveClientMixin {
  static const channel = MethodChannel('velvet/local_audio');
  List<Track> tracks = [];
  bool busy = false;
  bool demo = false;
  String? error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> load({bool pick = false}) async {
    if (busy) return;
    final scope = AppScope.of(context);
    setState(() {
      busy = true;
      error = null;
      demo = scope.sourceRegistry.selectedSourceId == 'preview';
    });
    try {
      if (demo) {
        tracks = [];
      } else {
        final files = await channel.invokeListMethod<dynamic>(pick ? 'pick' : 'list');
        tracks = [
          for (final row in files ?? const [])
            Track(id: row['uri'] as String, sourceId: 'device',
              title: row['name'] as String, artistName: 'On this device'),
        ];
      }
    } catch (_) {
      error = 'Could not open local audio. Try selecting the files again on Android.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final player = AppScope.of(context).player;
    return ListView(padding: const EdgeInsets.fromLTRB(6, 10, 6, 110), children: [
      const OfflineFiles(),
      if (!demo) ...[
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Expanded(child: Text('On this device',
            style: Theme.of(context).textTheme.titleLarge)),
          FilledButton.icon(
            onPressed: busy ? null : () => load(pick: true),
            icon: const Icon(Icons.add), label: const Text('Add audio')),
        ])),
      const SizedBox(height: 14),
      if (busy) const LinearProgressIndicator(),
      if (error != null) ListTile(title: Text(error!)),
      if (!busy && tracks.isEmpty && error == null)
        const ListTile(title: Text('Choose audio files from your phone to see them here.')),
      for (final track in tracks)
        TrackTile(track: track, onTap: () => player.playTrack(track, contextQueue: tracks)),
      ],
    ]);
  }
}
