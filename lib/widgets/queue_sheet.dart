import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import 'artwork_image.dart';

Future<void> showQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _QueueSheet(),
  );
}

class _QueueSheet extends StatelessWidget {
  const _QueueSheet();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return ListenableBuilder(
          listenable: scope.player,
          builder: (context, _) {
            final queue = scope.player.queue;
            final currentIndex = scope.player.currentIndex;

            return Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceHighlight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Up Next',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              '${queue.length} ${queue.length == 1 ? 'song' : 'songs'} • Drag to reorder',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (queue.length > 1)
                        TextButton(
                          onPressed: () => scope.player.clearQueue(keepCurrent: true),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.primarySoft,
                          ),
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: queue.isEmpty
                      ? const Center(
                          child: Text(
                            'Your queue is empty',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        )
                      : ReorderableListView.builder(
                          scrollController: scrollController,
                          itemCount: queue.length,
                          onReorder: scope.player.reorderQueue,
                          proxyDecorator: (child, index, animation) => Material(
                            color: AppTheme.surfaceHighlight,
                            borderRadius: BorderRadius.circular(12),
                            elevation: 6,
                            child: child,
                          ),
                          itemBuilder: (context, index) {
                            final track = queue[index];
                            final isCurrent = index == currentIndex;
                            return ListTile(
                              key: ValueKey('${track.uniqueKey}_$index'),
                              tileColor: isCurrent
                                  ? AppTheme.primary.withValues(alpha: 0.14)
                                  : null,
                              leading: ArtworkImage(
                                imageUrl: track.artworkUrl,
                                width: 46,
                                height: 46,
                                borderRadius: 10,
                              ),
                              title: Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isCurrent
                                      ? AppTheme.primarySoft
                                      : AppTheme.textPrimary,
                                  fontWeight: isCurrent
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                track.artistName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!isCurrent)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: AppTheme.textMuted,
                                      ),
                                      onPressed: () =>
                                          scope.player.removeFromQueue(index),
                                      tooltip: 'Remove from queue',
                                    ),
                                  const Icon(
                                    Icons.drag_handle_rounded,
                                    color: AppTheme.textMuted,
                                  ),
                                ],
                              ),
                              onTap: () => scope.player.jumpToQueueIndex(index),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
