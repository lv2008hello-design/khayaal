import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../models/music_collection.dart';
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
          return CustomScrollView(
            key: const PageStorageKey('favourites'),
            slivers: [
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('Favourites',
                      style: Theme.of(context).textTheme.headlineMedium)),
                    if (liked.any((t) => t.canStream))
                      FilledButton.icon(
                        onPressed: () => scope.player.playQueue(
                          liked.where((t) => t.canStream).toList(), shuffle: true),
                        icon: const Icon(Icons.shuffle_rounded, size: 17),
                        label: const Text('Shuffle'),
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text('${liked.length} liked songs', style: AppTheme.songDetails),
                ]),
              )),
              if (liked.isEmpty)
                const SliverToBoxAdapter(child: EmptyStateView(
                  icon: Icons.favorite_border_rounded, title: 'No favourites yet',
                  subtitle: 'Tap the heart on a song to save it here.')),
              SliverPadding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverList.builder(
                  itemCount: liked.length,
                  itemBuilder: (context, index) {
                    final track = liked[index];
                    return TrackTile(track: track, onTap: () =>
                      scope.player.playTrack(track, contextQueue: liked));
                  },
                )),
            ],
          );
        }
        return CustomScrollView(
          key: const PageStorageKey('playlists'),
          slivers: [
            // Playlists section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Playlists',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => showCreatePlaylistDialog(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240, mainAxisSpacing: 12,
                    crossAxisSpacing: 12, mainAxisExtent: 158 +
                        (MediaQuery.textScalerOf(context).scale(32) - 32).clamp(0.0, 96.0).toDouble(),
                  ),
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _PlaylistCard(
                      key: ValueKey(playlist.uniqueKey),
                      playlist: playlist,
                      onDelete: () => lib.deletePlaylist(playlist.id),
                      onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                        builder: (_) => CollectionDetailScreen(collection: playlist))),
                    );
                  },
                ),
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
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 18),
                  child: Text(
                    'Tap the bookmark icon on any album or playlist to save it here.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 18),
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

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({super.key, required this.playlist, required this.onTap,
    required this.onDelete});
  final MusicCollection playlist;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surface,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Stack(fit: StackFit.expand, children: [
            ArtworkImage(imageUrl: playlist.displayArtwork, borderRadius: 10,
              icon: Icons.queue_music_rounded),
            Positioned(top: 2, right: 2, child: Material(
              color: Colors.black54, shape: const CircleBorder(),
              child: PopupMenuButton<String>(
                tooltip: 'Playlist options',
                icon: const Icon(Icons.more_horiz, color: Colors.white),
                onSelected: (_) => onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
                ],
              ),
            )),
          ])),
          const SizedBox(height: 9),
          Text(playlist.title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: AppTheme.songTitle),
          const SizedBox(height: 4),
          Text('${playlist.effectiveTrackCount} songs', style: AppTheme.songDetails),
        ]),
      ),
    ),
  );
}
