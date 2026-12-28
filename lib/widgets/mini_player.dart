import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../screens/player_screen.dart';
import 'artwork_image.dart';

/// Persistent mini-player anchored above the bottom navigation bar.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([scope.player, scope.library]),
      builder: (context, _) {
        final track = scope.player.currentTrack;
        if (track == null) return const SizedBox.shrink();

        final liked = scope.library.isLiked(track);
        final durationMs = scope.player.duration.inMilliseconds;
        final posMs = scope.player.position.inMilliseconds;
        final progress = durationMs > 0
            ? (posMs / durationMs).clamp(0.0, 1.0).toDouble()
            : 0.0;

        return Dismissible(
          key: ValueKey('mini_${track.uniqueKey}'),
          direction: DismissDirection.horizontal,
          confirmDismiss: (direction) async {
            if (direction == DismissDirection.startToEnd) {
              await scope.player.skipToPrevious();
            } else {
              await scope.player.skipToNext();
            }
            return false;
          },
          child: Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.divider),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: () => PlayerScreen.open(context),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      child: Row(
                        children: [
                          Hero(
                            tag: 'player_artwork',
                            child: ArtworkImage(
                              imageUrl: track.artworkUrl,
                              width: 46,
                              height: 46,
                              borderRadius: 12,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  scope.player.isLoading
                                      ? 'Buffering…'
                                      : track.artistName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: scope.player.lastError != null
                                        ? AppTheme.error
                                        : AppTheme.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: liked ? 'Remove from favourites' : 'Add to favourites',
                            onPressed: () => scope.library.toggleLike(track),
                            icon: Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              size: 20, color: liked ? const Color(0xffff4859) : AppTheme.textSecondary),
                            visualDensity: VisualDensity.compact,
                          ),
                          IconButton(
                            onPressed: scope.player.togglePlayPause,
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.surface,
                              foregroundColor: AppTheme.textPrimary, elevation: 5,
                              minimumSize: const Size(40, 40),
                            ),
                            icon: Icon(scope.player.isPlaying
                                ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              size: 23),
                            tooltip: scope.player.isPlaying ? 'Pause' : 'Play',
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 9),
                      child: ClipRRect(borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: progress, minHeight: 2,
                          backgroundColor: AppTheme.background,
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFB2BDD0)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
