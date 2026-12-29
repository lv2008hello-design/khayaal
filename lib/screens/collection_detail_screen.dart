import 'download_picker.dart';
import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/errors/app_exceptions.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/playback_router.dart';
import '../models/music_collection.dart';
import '../models/track.dart';
import '../widgets/artwork_image.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/error_state_view.dart';
import '../widgets/track_tile.dart';
import '../widgets/khayaal_chrome.dart';

class CollectionDetailScreen extends StatefulWidget {
  const CollectionDetailScreen({super.key, required this.collection});

  final MusicCollection collection;

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  List<Track> _remoteTracks = [];
  bool _isLoading = false;
  String? _errorMessage;

  bool get _isLocalDynamic =>
      widget.collection.sourceId == 'local' ||
      widget.collection.sourceId == 'local_liked' ||
      widget.collection.sourceId == 'local_view';

  @override
  void initState() {
    super.initState();
    if (!_isLocalDynamic && widget.collection.tracks.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadTracks());
    }
  }

  Future<void> _loadTracks() async {
    final scope = AppScope.of(context);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final tracks = await scope.sourceRegistry.getCollectionTracks(
        widget.collection.sourceId,
        widget.collection.id,
      );
      if (mounted) {
        setState(() {
          _remoteTracks = tracks;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = mapToAppException(e).userMessage;
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return ListenableBuilder(
      listenable: scope.library,
      builder: (context, _) {
        final col = _resolveCurrentCollection(scope);
        final tracks = _isLocalDynamic || widget.collection.tracks.isNotEmpty
            ? col.tracks
            : _remoteTracks;
        final isSaved = scope.library.isAlbumSaved(col);

        void addSongs() {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => DownloadPicker(playlistId: col.id),
          ));
        }

        return KhayaalPage(
          body: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const BackButton(),
                    Expanded(child: Text(col.isUserCreated ? 'Playlist' :
                      (col.isAlbum ? 'Album' : 'Collection'),
                      style: Theme.of(context).textTheme.headlineMedium)),
                    if (col.isUserCreated)
                      IconButton(onPressed: addSongs, tooltip: 'Add songs',
                        icon: const Icon(Icons.playlist_add_rounded)),
                    if (!col.isUserCreated &&
                        col.sourceId != 'local_liked' && col.sourceId != 'local_view')
                      IconButton(
                        onPressed: () => scope.library.toggleSaveAlbum(
                          col.copyWith(tracks: tracks, trackCount: tracks.length)),
                        icon: Icon(isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
                        tooltip: isSaved ? 'Remove from library' : 'Save to library',
                      ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    ArtworkImage(imageUrl: col.displayArtwork, width: 120, height: 120,
                      borderRadius: 14, icon: col.isAlbum ? Icons.album_rounded : Icons.queue_music_rounded),
                    const SizedBox(width: 16),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(col.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      Text('${col.ownerName ?? 'Khayaal'} · ${tracks.isNotEmpty ? tracks.length : col.effectiveTrackCount} songs',
                        style: AppTheme.songDetails),
                      if (col.description != null && col.description!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(col.description!, maxLines: 3, overflow: TextOverflow.ellipsis,
                          style: AppTheme.songDetails),
                      ],
                    ])),
                  ]),
                ]),
              )),
              if (tracks.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => scope.player.playQueue(tracks),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play All'),
                          ),
                        ),
                        if (tracks.any((t) => t.canStream)) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => scope.player.playQueue(
                                tracks.where((t) => t.canStream).toList(),
                                shuffle: true,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.textPrimary,
                                side: const BorderSide(color: AppTheme.divider),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.shuffle_rounded, size: 20),
                              label: const Text('Shuffle'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (col.isUserCreated && tracks.isEmpty)
                SliverToBoxAdapter(child: _AddSongs(onTap: addSongs)),
              if (_isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.primarySoft,
                    ),
                  ),
                )
              else if (_errorMessage != null)
                SliverFillRemaining(
                  child: ErrorStateView(
                    title: 'Could not load tracks',
                    message: _errorMessage!,
                    onRetry: _loadTracks,
                  ),
                )
              else if (tracks.isEmpty)
                const SliverFillRemaining(
                  child: EmptyStateView(
                    icon: Icons.music_note_outlined,
                    title: 'No songs here yet',
                    subtitle: 'Add songs to start listening from this collection.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                  sliver: SliverList.builder(
                    itemCount: tracks.length,
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return TrackTile(
                        track: track,
                        onTap: () => playOrOpenTrack(
                          context,
                          track: track,
                          contextQueue: tracks,
                        ),
                        onRemove: col.isUserCreated
                            ? () => scope.library.removeTrackFromPlaylist(
                                  col.id,
                                  track,
                                )
                            : null,
                      );
                    },
                  ),
                ),
              if (col.isUserCreated && tracks.isNotEmpty)
                SliverToBoxAdapter(child: _AddSongs(onTap: addSongs)),
            ],
          ),
        );
      },
    );
  }

  MusicCollection _resolveCurrentCollection(AppScope scope) {
    if (widget.collection.sourceId == 'local_liked') {
      final liked = scope.library.likedTracks;
      return widget.collection.copyWith(tracks: liked, trackCount: liked.length);
    }
    if (widget.collection.isUserCreated) {
      return scope.library.getPlaylistById(widget.collection.id) ??
          widget.collection;
    }
    return widget.collection;
  }
}

class _AddSongs extends StatelessWidget {
  const _AddSongs({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.add_rounded),
    title: const Text('Add songs'),
    subtitle: const Text('From Downloads'),
    onTap: onTap,
  );
}
