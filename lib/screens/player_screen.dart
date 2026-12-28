import 'dart:ui';
import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../controllers/player_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/artist.dart';
import '../widgets/artwork_image.dart';
import '../widgets/offline_files.dart';
import '../widgets/playlist_picker_sheet.dart';
import '../widgets/queue_sheet.dart';
import 'artist_detail_screen.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => const PlayerScreen(),
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      ),
    );
  }

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  double? _dragSeekMs;
  double _downDrag = 0;

  // Keep swipe recognition off the sliders and playback buttons.
  Widget _swipeToMinimize(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: (_) => _downDrag = 0,
    onVerticalDragUpdate: (details) {
      _downDrag += details.primaryDelta ?? 0;
    },
    onVerticalDragCancel: () => _downDrag = 0,
    onVerticalDragEnd: (details) {
      final velocity = details.primaryVelocity ?? 0;
      final dismiss = _downDrag > 85 ||
          (_downDrag > 20 && velocity > 650);
      _downDrag = 0;
      if (dismiss && mounted) Navigator.of(context).maybePop();
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: ListenableBuilder(
        listenable: Listenable.merge([scope.player, scope.library]),
        builder: (context, _) {
          final player = scope.player;
          final track = player.currentTrack;

          if (track == null) {
            return SafeArea(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.music_off_rounded,
                      size: 48,
                      color: AppTheme.textMuted,
                    ),
                    const SizedBox(height: 12),
                    const Text('No track selected'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Go back'),
                    ),
                  ],
                ),
              ),
            );
          }

          final isLiked = scope.library.isLiked(track);
          final duration = player.duration;
          final durationMs =
              duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
          final currentMs =
              (_dragSeekMs ?? player.position.inMilliseconds.toDouble())
                  .clamp(0.0, durationMs);
          final displayedPosition = Duration(milliseconds: currentMs.round());

          return Stack(
            fit: StackFit.expand,
            children: [
              // Ambient blurred artwork backdrop
              if (track.artworkUrl != null)
                ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                  child: Opacity(
                    opacity: 0.22,
                    child: ArtworkImage(
                      imageUrl: track.artworkUrl,
                      fit: BoxFit.cover,
                      borderRadius: 0,
                    ),
                  ),
                ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF471B2C).withValues(alpha: 0.78),
                      AppTheme.background.withValues(alpha: 0.90),
                      AppTheme.background,
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final artworkSize =
                        (constraints.maxWidth - 64).clamp(180.0, 340.0);
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 32)
                              .clamp(0.0, double.infinity)
                              .toDouble(),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Top bar and artwork support downward swipe.
                            _swipeToMinimize(Row(
                              children: [
                                IconButton(
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 32,
                                  ),
                                  tooltip: 'Minimize player',
                                ),
                                Expanded(
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Now playing',
                                        style: TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.1,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${track.isYouTube ? 'YOUTUBE' : track.sourceId.toUpperCase()} • AUDIO ONLY',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppTheme.primarySoft,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      showPlaylistPickerSheet(context, track),
                                  icon: const Icon(Icons.playlist_add_rounded),
                                  tooltip: 'Add to playlist',
                                ),
                              ],
                            )),
                            const SizedBox(height: 16),
                            // Artwork
                            _swipeToMinimize(Hero(
                              tag: 'player_artwork',
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppTheme.primarySoft.withValues(alpha: 0.22)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.5),
                                      blurRadius: 32,
                                      offset: const Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: ArtworkImage(
                                  imageUrl: track.artworkUrl,
                                  width: artworkSize,
                                  height: artworkSize,
                                  borderRadius: 19,
                                ),
                              ),
                            )),
                            const SizedBox(height: 24),
                            // Inline playback error banner (if any)
                            if (player.lastError != null)
                              Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.error.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppTheme.error.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: AppTheme.error,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        player.lastError!.message,
                                        style: const TextStyle(
                                          color: AppTheme.textPrimary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    if (player.lastError!.canRetry)
                                      TextButton(
                                        onPressed: player.retryCurrentTrack,
                                        child: const Text('Retry'),
                                      ),
                                  ],
                                ),
                              ),
                            // Track title, artist, like
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        track.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall,
                                      ),
                                      const SizedBox(height: 4),
                                      GestureDetector(
                                        onTap: track.artistId != null &&
                                                track.artistId!.isNotEmpty
                                            ? () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        ArtistDetailScreen(
                                                      artist: Artist(
                                                        id: track.artistId!,
                                                        sourceId: track.sourceId,
                                                        name: track.artistName,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                            : null,
                                        child: Text(
                                          track.artistName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppTheme.textSecondary,
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      scope.library.toggleLike(track),
                                  icon: Icon(
                                    isLiked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    color: isLiked
                                        ? AppTheme.error
                                        : AppTheme.textPrimary,
                                    size: 28,
                                  ),
                                  tooltip: isLiked ? 'Unlike' : 'Like song',
                                ),
                                PlayerDownloadButton(track: track),
                              ],
                            ),
                            const SizedBox(height: 16),
                            // Seek bar & timestamps
                            Slider(
                              value: currentMs,
                              max: durationMs,
                              onChanged: (value) {
                                setState(() => _dragSeekMs = value);
                              },
                              onChangeEnd: (value) {
                                setState(() => _dragSeekMs = null);
                                player.seek(
                                  Duration(milliseconds: value.round()),
                                );
                              },
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    Formatters.duration(displayedPosition),
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (player.isLoading)
                                    const Text(
                                      'Buffering…',
                                      style: TextStyle(
                                        color: AppTheme.primarySoft,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  Text(
                                    Formatters.duration(duration),
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            // Primary playback controls
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  onPressed: player.toggleShuffle,
                                  icon: Icon(
                                    Icons.shuffle_rounded,
                                    color: player.shuffleEnabled
                                        ? AppTheme.primarySoft
                                        : AppTheme.textSecondary,
                                    size: 24,
                                  ),
                                  tooltip: 'Shuffle',
                                ),
                                IconButton(
                                  onPressed: player.skipToPrevious,
                                  icon: const Icon(
                                    Icons.skip_previous_rounded,
                                    size: 38,
                                    color: AppTheme.textPrimary,
                                  ),
                                  tooltip: 'Previous',
                                ),
                                Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    color: AppTheme.primarySoft,
                                    borderRadius: BorderRadius.circular(26),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.primary
                                            .withValues(alpha: 0.45),
                                        blurRadius: 20,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: IconButton(
                                          onPressed: player.togglePlayPause,
                                          icon: Icon(
                                            player.isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            size: 40,
                                            color: AppTheme.background,
                                          ),
                                          tooltip: player.isPlaying
                                              ? 'Pause'
                                              : 'Play',
                                        ),
                                ),
                                IconButton(
                                  onPressed: player.skipToNext,
                                  icon: const Icon(
                                    Icons.skip_next_rounded,
                                    size: 38,
                                    color: AppTheme.textPrimary,
                                  ),
                                  tooltip: 'Next',
                                ),
                                IconButton(
                                  onPressed: player.cycleRepeatMode,
                                  icon: Icon(
                                    player.repeatMode == RepeatModeOption.one
                                        ? Icons.repeat_one_rounded
                                        : Icons.repeat_rounded,
                                    color: player.repeatMode ==
                                            RepeatModeOption.off
                                        ? AppTheme.textSecondary
                                        : AppTheme.primarySoft,
                                    size: 24,
                                  ),
                                  tooltip: 'Repeat mode',
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            // Volume slider + queue button
                            Row(
                              children: [
                                Icon(
                                  player.volume == 0
                                      ? Icons.volume_off_rounded
                                      : player.volume < 0.5
                                          ? Icons.volume_down_rounded
                                          : Icons.volume_up_rounded,
                                  color: AppTheme.textSecondary,
                                  size: 20,
                                ),
                                Expanded(
                                  child: Slider(
                                    value: player.volume,
                                    onChanged: player.setVolume,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => showQueueSheet(context),
                                  icon: const Icon(
                                    Icons.queue_music_rounded,
                                    color: AppTheme.textPrimary,
                                  ),
                                  tooltip: 'Queue',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
