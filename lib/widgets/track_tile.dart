import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/track.dart';
import 'artwork_image.dart';
import 'track_options_sheet.dart';

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.trailing,
    this.onRemove,
    this.showLikeButton = true,
    this.indexNumber,
  });

  final Track track;
  final VoidCallback onTap;
  final Widget? trailing;
  final VoidCallback? onRemove;
  final bool showLikeButton;
  final int? indexNumber;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([scope.player, scope.library]),
      builder: (context, _) {
        final isActive = scope.player.currentTrack?.uniqueKey == track.uniqueKey;
        final isPlaying = isActive && scope.player.isPlaying;
        final isLiked = scope.library.isLiked(track);
        final isUnavailable = track.isUnsupportedSource;

        return Material(
          color: isActive
              ? AppTheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Opacity(
              opacity: isUnavailable ? 0.55 : 1.0,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (indexNumber != null)
                    SizedBox(
                      width: 26,
                      child: Center(
                        child: isActive
                            ? Icon(
                                isPlaying
                                    ? Icons.graphic_eq_rounded
                                    : Icons.pause_rounded,
                                color: AppTheme.primarySoft,
                                size: 18,
                              )
                            : Text(
                                '$indexNumber',
                                style: const TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                      ),
                    ),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      ArtworkImage(
                        imageUrl: track.artworkUrl,
                        width: 52,
                        height: 52,
                        borderRadius: 11,
                      ),
                      if (isActive && indexNumber == null)
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.pause_rounded,
                            color: AppTheme.primarySoft,
                            size: 22,
                          ),
                        ),
                    ],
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
                          style: TextStyle(
                            color: isActive
                                ? AppTheme.primarySoft
                                : AppTheme.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                track.artistName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            if (isUnavailable) ...[
                              const Text(
                                '  •  ',
                                style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                              const Text(
                                'Unavailable',
                                style: TextStyle(
                                  color: AppTheme.error,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ] else if (track.duration > Duration.zero) ...[
                              const Text(
                                '  •  ',
                                style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                Formatters.duration(track.duration),
                                style: const TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (showLikeButton)
                    IconButton(
                      onPressed: () => scope.library.toggleLike(track),
                      icon: Icon(
                        isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isLiked ? AppTheme.error : AppTheme.textMuted,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                      tooltip: isLiked ? 'Remove from Liked' : 'Like song',
                    ),
                  trailing ??
                      IconButton(
                        onPressed: () => showTrackOptionsSheet(
                          context,
                          track: track,
                          onRemoveFromPlaylist: onRemove,
                        ),
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          color: AppTheme.textMuted,
                          size: 20,
                        ),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'More options',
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
