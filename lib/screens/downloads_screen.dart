import '../widgets/offline_files.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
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
    return CustomScrollView(
      key: const PageStorageKey('downloads'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          sliver: SliverToBoxAdapter(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Downloads', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              ListenableBuilder(
                listenable: offlineDownloads,
                builder: (context, _) => Text(
                  '${offlineDownloads.saved.length} downloaded · ${tracks.length} on this device',
                  style: AppTheme.songDetails),
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: offlineDownloads,
                builder: (context, _) {
                  final queue = [...offlineDownloads.saved.values, ...tracks]
                      .where((track) => track.canStream).toList();
                  if (queue.isEmpty) return const SizedBox.shrink();
                  return Padding(padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(child: FilledButton.icon(
                        onPressed: () => player.playQueue(queue),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play All'),
                      )),
                      const SizedBox(width: 12),
                      Expanded(child: OutlinedButton.icon(
                        onPressed: () => player.playQueue(queue, shuffle: true),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Shuffle'),
                      )),
                    ]));
                },
              ),
              if (!demo)
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: busy ? null : () => load(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh device audio'),
                )),
            ],
          )),
        ),
        const SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          sliver: OfflineFilesSliver(),
        ),
        if (!demo) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            sliver: SliverToBoxAdapter(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('On this device', style: AppTheme.editorial),
                const SizedBox(height: 8),
                if (busy) const LinearProgressIndicator(),
                if (error != null) ListTile(title: Text(error!)),
                if (!busy && tracks.isEmpty && error == null)
                  const ListTile(title: Text('Choose audio files from your phone to see them here.')),
              ],
            )),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, index) {
                final track = tracks[index];
                return TrackTile(key: ValueKey('${track.uniqueKey}_$index'), track: track,
                  showLikeButton: false,
                  onTap: () => player.playTrack(track, contextQueue: tracks));
              },
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            sliver: SliverToBoxAdapter(child: OutlinedButton.icon(
              onPressed: busy ? null : () => load(pick: true),
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Import from device'),
            )),
          ),
        ] else
          const SliverToBoxAdapter(child: SizedBox(height: 18)),
      ],
    );
  }
}
