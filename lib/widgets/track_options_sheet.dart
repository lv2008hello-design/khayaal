import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../models/artist.dart';
import '../models/track.dart';
import '../screens/artist_detail_screen.dart';
import 'artwork_image.dart';
import 'playlist_picker_sheet.dart';

Future<void> showTrackOptionsSheet(
  BuildContext context, {
  required Track track,
  VoidCallback? onRemoveFromPlaylist,
}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => _TrackOptionsSheet(
      track: track,
      onRemoveFromPlaylist: onRemoveFromPlaylist,
    ),
  );
}

class _TrackOptionsSheet extends StatelessWidget {
  const _TrackOptionsSheet({
    required this.track,
    this.onRemoveFromPlaylist,
  });

  final Track track;
  final VoidCallback? onRemoveFromPlaylist;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final isLiked = scope.library.isLiked(track);
    final sourceLabel = track.isYouTube
        ? 'Online track'
        : switch (track.sourceId) {
            'device' => 'On this device',
            'offline' => 'Downloaded track',
            _ => 'Source: ${track.sourceId.toUpperCase()}',
          };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.surfaceHighlight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                ArtworkImage(
                  imageUrl: track.artworkUrl,
                  width: 56,
                  height: 56,
                  borderRadius: 12,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track.isUnsupportedSource
                            ? 'Source: ARCHIVE • UNAVAILABLE'
                            : '$sourceLabel${track.genre != null ? ' • ${track.genre}' : ''}',
                        style: TextStyle(
                          color: track.isUnsupportedSource
                              ? AppTheme.error
                              : AppTheme.primarySoft,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _option(
              context,
              icon: isLiked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              iconColor: isLiked ? AppTheme.error : null,
              label: isLiked ? 'Remove from Liked Songs' : 'Like song',
              onTap: () {
                scope.library.toggleLike(track);
                Navigator.pop(context);
              },
            ),
            if (track.canStream) ...[
              _option(
                context,
                icon: Icons.playlist_play_rounded,
                label: 'Play next',
                onTap: () {
                  scope.player.playNext(track);
                  Navigator.pop(context);
                },
              ),
              _option(
                context,
                icon: Icons.add_to_queue_rounded,
                label: 'Add to queue',
                onTap: () {
                  scope.player.addToQueue(track);
                  Navigator.pop(context);
                },
              ),
            ],
            _option(
              context,
              icon: Icons.playlist_add_rounded,
              label: 'Add to playlist',
              onTap: () {
                Navigator.pop(context);
                showPlaylistPickerSheet(context, track);
              },
            ),
            if (track.artistId != null && track.artistId!.isNotEmpty)
              _option(
                context,
                icon: Icons.person_outline_rounded,
                label: 'View artist',
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ArtistDetailScreen(
                        artist: Artist(
                          id: track.artistId!,
                          sourceId: track.sourceId,
                          name: track.artistName,
                        ),
                      ),
                    ),
                  );
                },
              ),
            if (onRemoveFromPlaylist != null)
              _option(
                context,
                icon: Icons.remove_circle_outline_rounded,
                iconColor: AppTheme.error,
                label: 'Remove from this playlist',
                onTap: () {
                  Navigator.pop(context);
                  onRemoveFromPlaylist!();
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _option(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: iconColor ?? AppTheme.textPrimary, size: 22),
      title: Text(
        label,
        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14.5),
      ),
      onTap: onTap,
    );
  }
}
