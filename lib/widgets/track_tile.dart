import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/track.dart';
import 'artwork_image.dart';
import 'track_options_sheet.dart';

/// Artwork-first song rows shared by the feed, search and music library.
/// Playback progress changes do not rebuild every visible song row.
class TrackTile extends StatefulWidget {
  const TrackTile({
    super.key, required this.track, required this.onTap,
    this.trailing, this.onRemove, this.showLikeButton = true, this.indexNumber,
  });

  final Track track;
  final VoidCallback onTap;
  final Widget? trailing;
  final VoidCallback? onRemove;
  final bool showLikeButton;
  final int? indexNumber;

  @override
  State<TrackTile> createState() => _TrackTileState();
}

class _TrackTileState extends State<TrackTile> {
  AppScope? _scope;
  (bool, bool, bool) _selection = (false, false, false);

  (bool, bool, bool) _readSelection() {
    final scope = _scope!;
    final active = scope.player.currentTrack?.uniqueKey == widget.track.uniqueKey;
    return (active, active && scope.player.isPlaying, scope.library.isLiked(widget.track));
  }

  void _refreshSelection() {
    final next = _readSelection();
    if (mounted && next != _selection) setState(() => _selection = next);
  }

  void _refreshPlayback() {
    final player = _scope!.player;
    final active = player.currentTrack?.uniqueKey == widget.track.uniqueKey;
    final next = (active, active && player.isPlaying, _selection.$3);
    if (mounted && next != _selection) setState(() => _selection = next);
  }

  void _detach() {
    _scope?.player.removeListener(_refreshPlayback);
    _scope?.library.removeListener(_refreshSelection);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    if (_scope != scope) {
      _detach();
      _scope = scope;
      scope.player.addListener(_refreshPlayback);
      scope.library.addListener(_refreshSelection);
    }
    _selection = _readSelection();
  }

  @override
  void didUpdateWidget(covariant TrackTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selection = _readSelection();
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope!;
    final track = widget.track;
    final (isActive, isPlaying, isLiked) = _selection;
    final unavailable = track.isUnsupportedSource;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: isActive ? AppTheme.selectedSurface : AppTheme.surface,
        borderRadius: BorderRadius.circular(17),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Opacity(
            opacity: unavailable ? .65 : 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
              child: Row(children: [
                if (widget.indexNumber != null)
                  SizedBox(width: 23, child: Text('${widget.indexNumber}',
                    style: AppTheme.songDetails)),
                Stack(alignment: Alignment.center, children: [
                  ArtworkImage(imageUrl: track.artworkUrl, width: 60, height: 60,
                    borderRadius: 12),
                  if (isActive)
                    Container(width: 60, height: 60,
                      decoration: BoxDecoration(color: Colors.black54,
                        borderRadius: BorderRadius.circular(12)),
                      child: Icon(isPlaying ? Icons.graphic_eq_rounded : Icons.pause_rounded,
                        color: Colors.white, size: 24)),
                ]),
                const SizedBox(width: 11),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: AppTheme.songTitle),
                    const SizedBox(height: 4),
                    Text(track.artistName, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppTheme.songDetails),
                    if (unavailable)
                      const Text('Unavailable', style: TextStyle(color: AppTheme.error, fontSize: 11)),
                  ],
                )),
                if (track.duration > Duration.zero) ...[
                  const SizedBox(width: 6),
                  Text(Formatters.duration(track.duration),
                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                ],
                if (widget.showLikeButton)
                  IconButton(
                    onPressed: () => scope.library.toggleLike(track),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: isLiked ? AppTheme.error : AppTheme.textSecondary, size: 20),
                    tooltip: isLiked ? 'Remove from favourites' : 'Add to favourites',
                  ),
                widget.trailing ?? IconButton(
                  onPressed: () => showTrackOptionsSheet(context, track: track,
                    onRemoveFromPlaylist: widget.onRemove),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.more_vert_rounded, color: AppTheme.textSecondary, size: 20),
                  tooltip: 'More options',
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
