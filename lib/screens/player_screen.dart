import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../controllers/player_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/artist.dart';
import '../models/playback_error.dart';
import '../models/track.dart';
import '../widgets/artwork_image.dart';
import '../widgets/offline_files.dart';
import '../widgets/playlist_picker_sheet.dart';
import '../widgets/queue_sheet.dart';
import '../widgets/selected_listenable_builder.dart';
import 'artist_detail_screen.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => const PlayerScreen(),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
              .chain(CurveTween(curve: Curves.easeOutCubic))
              .animate(animation),
          child: child,
        ),
      ),
    );
  }

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  double _downDrag = 0;

  // Do not put this gesture on the playback controls or sliders.
  Widget _swipeToMinimize(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: (_) => _downDrag = 0,
    onVerticalDragUpdate: (details) {
      _downDrag += details.primaryDelta ?? 0;
    },
    onVerticalDragCancel: () => _downDrag = 0,
    onVerticalDragEnd: (details) {
      final velocity = details.primaryVelocity ?? 0;
      final dismiss = _downDrag > 85 || (_downDrag > 20 && velocity > 650);
      _downDrag = 0;
      if (dismiss && mounted) Navigator.of(context).maybePop();
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final player = scope.player;

    // This route deliberately has no KhayaalPage header, tabs or mini player.
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
        child: SafeArea(
          child: SelectedListenableBuilder<(Track?, bool, PlaybackError?)>(
            listenable: Listenable.merge([player, scope.library]),
            select: () {
              final track = player.currentTrack;
              return (track, track != null && scope.library.isLiked(track),
                player.lastError);
            },
            builder: (context, value, _) {
              final (track, isLiked, error) = value;
              if (track == null) {
                return Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.music_off_rounded, size: 48,
                      color: AppTheme.textMuted),
                    const SizedBox(height: 12),
                    const Text('No track selected'),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => Navigator.pop(context),
                      child: const Text('Go back')),
                  ],
                ));
              }

              return LayoutBuilder(builder: (context, constraints) {
                final width = math.min(constraints.maxWidth, 480.0);
                final availableHeight = math.max(0.0, constraints.maxHeight - 24);
                final textGrowth = math.max(0.0,
                  MediaQuery.textScalerOf(context).scale(85) - 85);
                // Reserve space for the header, two title lines, controls and
                // sliders. On compact phones the artwork shrinks first.
                final reserved = 350.0 + textGrowth + (error != null ? 80 : 0);
                final artworkSize = math.min(
                  math.max(0.0, width - 50),
                  math.max(104.0, availableHeight - reserved),
                );
                return Center(
                  child: SizedBox(
                    width: width,
                    height: constraints.maxHeight,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      // Scrolling is only a fallback for very small displays,
                      // unusually long metadata, errors or large text scaling.
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: availableHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _swipeToMinimize(Row(children: [
                              IconButton(
                                onPressed: () => Navigator.maybePop(context),
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                                tooltip: 'Minimize player',
                              ),
                              const Expanded(child: Text('Now Playing',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary))),
                              IconButton(
                                onPressed: () => showPlaylistPickerSheet(context, track),
                                icon: const Icon(Icons.playlist_add_rounded),
                                tooltip: 'Add to playlist',
                              ),
                            ])),
                            const SizedBox(height: 12),
                            _swipeToMinimize(Hero(
                              tag: 'player_artwork',
                              child: RepaintBoundary(
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: AppTheme.divider),
                                  ),
                                  child: ArtworkImage(
                                    imageUrl: track.artworkUrl,
                                    width: artworkSize, height: artworkSize,
                                    borderRadius: 19,
                                  ),
                                ),
                              ),
                            )),
                            const SizedBox(height: 16),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(children: [
                                  const Icon(Icons.error_outline_rounded, color: AppTheme.error),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(error.message,
                                    style: const TextStyle(color: AppTheme.error, fontSize: 12))),
                                  if (error.canRetry)
                                    TextButton(onPressed: player.retryCurrentTrack,
                                      child: const Text('Retry')),
                                ]),
                              ),
                            Row(children: [
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(track.title, maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.headlineSmall),
                                  const SizedBox(height: 4),
                                  GestureDetector(
                                    onTap: track.artistId != null &&
                                        track.artistId!.isNotEmpty
                                        ? () => Navigator.push(context, MaterialPageRoute(
                                          builder: (_) => ArtistDetailScreen(artist: Artist(
                                            id: track.artistId!, sourceId: track.sourceId,
                                            name: track.artistName))))
                                        : null,
                                    child: Text(track.artistName, maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 15.5)),
                                  ),
                                ],
                              )),
                              IconButton(
                                onPressed: () => scope.library.toggleLike(track),
                                icon: Icon(isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  color: isLiked ? AppTheme.error : AppTheme.textPrimary, size: 28),
                                tooltip: isLiked ? 'Unlike' : 'Like song',
                              ),
                              PlayerDownloadButton(track: track),
                            ]),
                            const SizedBox(height: 8),
                            _PlayerSeekBar(key: ValueKey(track.uniqueKey), player: player),
                            const SizedBox(height: 8),
                            _PlaybackControls(player: player),
                            const SizedBox(height: 8),
                            _VolumeControls(player: player),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              });
            },
          ),
        ),
      ),
    );
  }
}

/// Playback ticks and drag updates rebuild this section, not the album art.
class _PlayerSeekBar extends StatefulWidget {
  const _PlayerSeekBar({super.key, required this.player});
  final PlayerController player;

  @override
  State<_PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<_PlayerSeekBar> {
  double? _dragSeekMs;

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return RepaintBoundary(
      child: SelectedListenableBuilder<(Duration, Duration, String?)>(
        listenable: player,
        select: () => (player.position, player.duration, player.loadingLabel),
        builder: (context, value, _) {
          final (position, duration, loading) = value;
          final maxMs = math.max(1.0, duration.inMilliseconds.toDouble());
          final currentMs = (_dragSeekMs ?? position.inMilliseconds.toDouble())
              .clamp(0.0, maxMs).toDouble();
          return Column(children: [
            Slider(
              value: currentMs,
              max: maxMs,
              onChanged: duration > Duration.zero
                  ? (v) => setState(() => _dragSeekMs = v) : null,
              onChangeEnd: duration > Duration.zero ? (v) {
                setState(() => _dragSeekMs = null);
                player.seek(Duration(milliseconds: v.round()));
              } : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(Formatters.duration(Duration(milliseconds: currentMs.round())),
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                  if (loading != null)
                    Text(loading, style: const TextStyle(
                      color: AppTheme.primarySoft, fontSize: 11.5)),
                  Text(Formatters.duration(duration),
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                ],
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _PlaybackControls extends StatelessWidget {
  const _PlaybackControls({required this.player});
  final PlayerController player;

  @override
  Widget build(BuildContext context) =>
      SelectedListenableBuilder<(bool, bool, RepeatModeOption)>(
        listenable: player,
        select: () => (player.isPlaying, player.shuffleEnabled, player.repeatMode),
        builder: (context, value, _) {
          final (playing, shuffle, repeat) = value;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: player.toggleShuffle,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.shuffle_rounded, size: 24,
                  color: shuffle ? AppTheme.primarySoft : AppTheme.textSecondary),
                tooltip: 'Shuffle',
              ),
              IconButton(
                onPressed: player.skipToPrevious,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.skip_previous_rounded, size: 32,
                  color: AppTheme.textPrimary),
                tooltip: 'Previous',
              ),
              SizedBox.square(
                dimension: 62,
                child: IconButton(
                  style: IconButton.styleFrom(backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white, shape: const CircleBorder()),
                  onPressed: player.togglePlayPause,
                  icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 36),
                  tooltip: playing ? 'Pause' : 'Play',
                ),
              ),
              IconButton(
                onPressed: player.skipToNext,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.skip_next_rounded, size: 32,
                  color: AppTheme.textPrimary),
                tooltip: 'Next',
              ),
              IconButton(
                onPressed: player.cycleRepeatMode,
                visualDensity: VisualDensity.compact,
                icon: Icon(repeat == RepeatModeOption.one
                    ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                  size: 24, color: repeat == RepeatModeOption.off
                    ? AppTheme.textSecondary : AppTheme.primarySoft),
                tooltip: 'Repeat mode',
              ),
            ],
          );
        },
      );
}

class _VolumeControls extends StatelessWidget {
  const _VolumeControls({required this.player});
  final PlayerController player;

  @override
  Widget build(BuildContext context) => SelectedListenableBuilder<double>(
    listenable: player,
    select: () => player.volume,
    builder: (context, volume, _) => Row(children: [
      Icon(volume == 0 ? Icons.volume_off_rounded
        : volume < .5 ? Icons.volume_down_rounded : Icons.volume_up_rounded,
        color: AppTheme.textSecondary, size: 20),
      Expanded(child: Slider(value: volume, onChanged: player.setVolume)),
      IconButton(
        onPressed: () => showQueueSheet(context),
        icon: const Icon(Icons.queue_music_rounded, color: AppTheme.textPrimary),
        tooltip: 'Queue',
      ),
    ]),
  );
}
