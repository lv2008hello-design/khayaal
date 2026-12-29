import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../screens/player_screen.dart';
import '../models/track.dart';
import 'artwork_image.dart';
import 'selected_listenable_builder.dart';

/// Persistent mini-player beneath the current page.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return SelectedListenableBuilder<(Track?, bool, bool, bool, bool)>(
      listenable: Listenable.merge([scope.player, scope.library]),
      select: () {
        final track = scope.player.currentTrack;
        return (track, track != null && scope.library.isLiked(track),
          scope.player.isLoading, scope.player.isPlaying,
          scope.player.lastError != null);
      },
      builder: (context, value, _) {
        final (track, liked, loading, playing, hasError) = value;
        if (track == null) return const SizedBox.shrink();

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
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
                      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                      child: Row(
                        children: [
                          Hero(
                            tag: 'player_artwork',
                            child: ArtworkImage(
                              imageUrl: track.artworkUrl,
                              width: 50,
                              height: 50,
                              borderRadius: 12,
                            ),
                          ),
                          const SizedBox(width: 10),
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
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  loading
                                      ? 'Buffering…'
                                      : track.artistName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: hasError
                                        ? AppTheme.error
                                        : AppTheme.textSecondary,
                                    fontSize: 13,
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
                            icon: Icon(playing
                                ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              size: 23),
                            tooltip: playing ? 'Pause' : 'Play',
                          ),
                          IconButton(
                            onPressed: scope.player.skipToNext,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.skip_next_rounded, size: 22),
                            tooltip: 'Next song',
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 9),
                      child: ClipRRect(borderRadius: BorderRadius.circular(3),
                        child: RepaintBoundary(
                          child: SelectedListenableBuilder<double>(
                            listenable: scope.player,
                            select: () {
                              final duration = scope.player.duration.inMilliseconds;
                              return duration > 0
                                  ? (scope.player.position.inMilliseconds / duration).clamp(0.0, 1.0).toDouble()
                                  : 0.0;
                            },
                            builder: (context, progress, _) => LinearProgressIndicator(
                              value: progress, minHeight: 3,
                              backgroundColor: AppTheme.background,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accentWarm),
                            ),
                          ),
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
