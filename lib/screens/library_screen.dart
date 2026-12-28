import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../widgets/artwork_image.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/playlist_picker_sheet.dart';
import 'collection_detail_screen.dart';
import '../widgets/track_tile.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, this.favourites = false});
  final bool favourites;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return ListenableBuilder(
      listenable: scope.library,
      builder: (context, _) {
        final lib = scope.library;
        final liked = lib.likedTracks;
        final playlists = lib.userPlaylists;
        final savedAlbums = lib.savedAlbums;

        if (favourites) {
          return ListView(
            key: const PageStorageKey('favourites'),
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 108),
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                child: Text('Liked Songs', style: Theme.of(context).textTheme.titleLarge)),
              if (liked.isEmpty)
                const ListTile(leading: Icon(Icons.favorite_border_rounded),
                  title: Text('Tap the heart on a song to save it here.')),
              for (final track in liked)
                TrackTile(track: track, onTap: () =>
                  scope.player.playTrack(track, contextQueue: liked)),
            ],
          );
        }
        return CustomScrollView(
          key: const PageStorageKey('playlists'),
          slivers: [
            // Playlists section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Playlists',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => showCreatePlaylistDialog(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primarySoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (playlists.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.divider),
                    ),
                    child: EmptyStateView(
                      icon: Icons.queue_music_rounded,
                      title: 'No playlists yet',
                      subtitle:
                          'Create custom playlists to organize your favorite tracks.',
                      actionLabel: 'Create Playlist',
                      onAction: () => showCreatePlaylistDialog(context),
                    ),
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: playlists.length,
                itemBuilder: (context, index) {
                  final playlist = playlists[index];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    leading: ArtworkImage(
                      imageUrl: playlist.displayArtwork,
                      width: 54,
                      height: 54,
                      borderRadius: 12,
                      icon: Icons.queue_music_rounded,
                    ),
                    title: Text(
                      playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${playlist.effectiveTrackCount} songs',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: AppTheme.textMuted,
                      ),
                      onSelected: (value) async {
                        if (value == 'delete') {
                          await lib.deletePlaylist(playlist.id);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete playlist'),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CollectionDetailScreen(
                          collection: playlist,
                        ),
                      ),
                    ),
                  );
                },
              ),
            // Saved Albums & Collections
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
                child: Text(
                  'Saved Albums & Collections',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (savedAlbums.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 110),
                  child: Text(
                    'Tap the bookmark icon on any album or playlist to save it here.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 110),
                sliver: SliverList.builder(
                  itemCount: savedAlbums.length,
                  itemBuilder: (context, index) {
                    final album = savedAlbums[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: ArtworkImage(
                        imageUrl: album.displayArtwork,
                        width: 54,
                        height: 54,
                        borderRadius: 12,
                        icon: album.isAlbum
                            ? Icons.album_rounded
                            : Icons.queue_music_rounded,
                      ),
                      title: Text(
                        album.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${album.isAlbum ? 'Album' : 'Playlist'} • ${album.effectiveTrackCount} tracks${album.ownerName != null ? ' • ${album.ownerName}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.bookmark_remove_outlined,
                          color: AppTheme.textMuted,
                        ),
                        tooltip: 'Remove from saved',
                        onPressed: () => lib.toggleSaveAlbum(album),
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CollectionDetailScreen(
                            collection: album,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
