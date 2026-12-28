import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../models/track.dart';
import 'artwork_image.dart';

/// Displays a modal sheet letting the user add [track] to any local playlist
/// or create a new playlist on the fly.
Future<void> showPlaylistPickerSheet(BuildContext context, Track track) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _PlaylistPickerSheet(track: track),
  );
}

Future<String?> showCreatePlaylistDialog(BuildContext context) async {
  final controller = TextEditingController();
  final descController = TextEditingController();

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('New Playlist'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Playlist name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: descController,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Description (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Create'),
        ),
      ],
    ),
  );

  if (result == true && context.mounted) {
    final name = controller.text.trim();
    if (name.isEmpty) return null;
    final created = await AppScope.of(context).library.createPlaylist(
          name: name,
          description: descController.text.trim(),
        );
    return created.id;
  }
  return null;
}

class _PlaylistPickerSheet extends StatelessWidget {
  const _PlaylistPickerSheet({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: ListenableBuilder(
          listenable: scope.library,
          builder: (context, _) {
            final playlists = scope.library.userPlaylists;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceHighlight,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Add to playlist',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: AppTheme.accentGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.add_rounded, color: Colors.white),
                  ),
                  title: const Text('Create new playlist'),
                  onTap: () async {
                    final createdId = await showCreatePlaylistDialog(context);
                    if (createdId != null && context.mounted) {
                      await scope.library.addTrackToPlaylist(createdId, track);
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added "${track.title}" to new playlist'),
                          ),
                        );
                      }
                    }
                  },
                ),
                const Divider(height: 20),
                if (playlists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No playlists yet. Create one above to organize your tracks.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.4,
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: playlists.length,
                      itemBuilder: (context, index) {
                        final playlist = playlists[index];
                        final alreadyAdded = playlist.tracks
                            .any((t) => t.uniqueKey == track.uniqueKey);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: ArtworkImage(
                            imageUrl: playlist.displayArtwork,
                            width: 48,
                            height: 48,
                            borderRadius: 10,
                            icon: Icons.queue_music_rounded,
                          ),
                          title: Text(playlist.title),
                          subtitle: Text('${playlist.effectiveTrackCount} songs'),
                          trailing: alreadyAdded
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppTheme.secondary,
                                )
                              : const Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: AppTheme.textMuted,
                                ),
                          onTap: () async {
                            final added = await scope.library
                                .addTrackToPlaylist(playlist.id, track);
                            if (context.mounted) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? 'Added to "${playlist.title}"'
                                        : 'Already in "${playlist.title}"',
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
