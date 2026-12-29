import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import '../models/track.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import 'artwork_image.dart';
import 'khayaal_chrome.dart';
import 'selected_listenable_builder.dart';

Future<void> showQueueSheet(BuildContext context) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => const KhayaalPage(body: _QueuePage()),
  ));
}

class _QueuePage extends StatelessWidget {
  const _QueuePage();

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;

    return SelectedListenableBuilder<(List<Track>, int)>(
      listenable: player,
      select: () => (player.queue, player.currentIndex),
      equals: (a, b) => a.$2 == b.$2 && listEquals(a.$1, b.$1),
      builder: (context, value, _) {
        final (queue, currentIndex) = value;

        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 3, 16, 10),
            child: Row(children: [
              const BackButton(),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Up Next', style: Theme.of(context).textTheme.headlineMedium),
                  Text('${queue.length} ${queue.length == 1 ? 'song' : 'songs'} · Drag to reorder',
                    style: AppTheme.songDetails),
                ],
              )),
              if (queue.length > 1)
                TextButton(onPressed: () => player.clearQueue(keepCurrent: true),
                  child: const Text('Clear')),
            ]),
          ),
          Expanded(
            child: queue.isEmpty
                ? const Center(child: Text('Your queue is empty'))
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    buildDefaultDragHandles: false,
                    itemCount: queue.length,
                    onReorder: player.reorderQueue,
                    proxyDecorator: (child, index, animation) => Material(
                      color: AppTheme.selectedSurface,
                      borderRadius: BorderRadius.circular(14),
                      elevation: 6,
                      child: child,
                    ),
                    itemBuilder: (context, index) {
                      final track = queue[index];
                      final current = index == currentIndex;
                      return Padding(
                        key: ValueKey('${track.uniqueKey}_$index'),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Material(
                          color: current ? AppTheme.selectedSurface : AppTheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => player.jumpToQueueIndex(index),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(9, 8, 4, 8),
                              child: Row(children: [
                                Stack(alignment: Alignment.center, children: [
                                  ArtworkImage(imageUrl: track.artworkUrl,
                                    width: 51, height: 51, borderRadius: 9),
                                  if (current)
                                    Container(width: 51, height: 51, color: Colors.black45,
                                      child: const Icon(Icons.graphic_eq_rounded,
                                        color: Colors.white)),
                                ]),
                                const SizedBox(width: 10),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: AppTheme.songTitle),
                                    const SizedBox(height: 3),
                                    Text(track.artistName, maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: AppTheme.songDetails),
                                  ],
                                )),
                                if (track.duration > Duration.zero)
                                  Text(Formatters.duration(track.duration),
                                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                                if (!current)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Remove from queue',
                                    onPressed: () => player.removeFromQueue(index),
                                    icon: const Icon(Icons.close_rounded, size: 17)),
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const SizedBox(width: 36, height: 44,
                                    child: Icon(Icons.drag_handle_rounded,
                                      color: AppTheme.textSecondary)),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }
}
