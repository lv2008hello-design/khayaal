import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/errors/app_exceptions.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../core/utils/playback_router.dart';
import '../models/artist.dart';
import '../models/track.dart';
import '../widgets/artwork_image.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/error_state_view.dart';
import '../widgets/track_tile.dart';
import '../widgets/khayaal_chrome.dart';

class ArtistDetailScreen extends StatefulWidget {
  const ArtistDetailScreen({super.key, required this.artist});

  final Artist artist;

  @override
  State<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends State<ArtistDetailScreen> {
  List<Track> _tracks = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTracks());
  }

  Future<void> _loadTracks() async {
    final scope = AppScope.of(context);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final tracks = await scope.sourceRegistry.getArtistTracks(
        widget.artist.sourceId,
        widget.artist.id,
      );
      if (mounted) {
        setState(() {
          _tracks = tracks;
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
    final artist = widget.artist;
    final avatar = artist.avatarUrl ??
        (_tracks.isNotEmpty ? _tracks.first.artworkUrl : null);

    return KhayaalPage(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: AppTheme.background,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 44, 20, 16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ArtworkImage(
                          imageUrl: avatar,
                          width: 112,
                          height: 112,
                          isCircular: true,
                          icon: Icons.person_rounded,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                artist.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineSmall,
                              ),
                            ),
                            if (artist.isVerified) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.verified_rounded,
                                color: AppTheme.primarySoft,
                                size: 20,
                              ),
                            ],
                          ],
                        ),
                        if (artist.followerCount > 0 || artist.trackCount > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${Formatters.compactCount(artist.followerCount)} followers • ${_tracks.isNotEmpty ? _tracks.length : artist.trackCount} tracks',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_tracks.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => playOrOpenTrack(
                          context,
                          track: _tracks.first,
                          contextQueue: _tracks,
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play Top Tracks'),
                      ),
                    ),
                    if (_tracks.any((t) => t.canStream)) ...[
                      const SizedBox(width: 12),
                      IconButton.filledTonal(
                        onPressed: () => scope.player.playQueue(
                          _tracks.where((t) => t.canStream).toList(),
                          shuffle: true,
                        ),
                        icon: const Icon(Icons.shuffle_rounded),
                        tooltip: 'Shuffle artist tracks',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_isLoading)
            const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(color: AppTheme.primarySoft),
              ),
            )
          else if (_errorMessage != null)
            SliverFillRemaining(
              child: ErrorStateView(
                title: 'Could not load artist tracks',
                message: _errorMessage!,
                onRetry: _loadTracks,
              ),
            )
          else if (_tracks.isEmpty)
            const SliverFillRemaining(
              child: EmptyStateView(
                icon: Icons.music_off_rounded,
                title: 'No streamable tracks',
                subtitle: 'This artist does not have any public streamable songs yet.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              sliver: SliverList.builder(
                itemCount: _tracks.length,
                itemBuilder: (context, index) {
                  final track = _tracks[index];
                  return TrackTile(
                    track: track,
                    onTap: () => playOrOpenTrack(
                      context,
                      track: track,
                      contextQueue: _tracks,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
