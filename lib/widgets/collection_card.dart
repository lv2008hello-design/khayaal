import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/music_collection.dart';
import 'artwork_image.dart';

class CollectionCard extends StatelessWidget {
  const CollectionCard({
    super.key,
    required this.collection,
    required this.onTap,
    this.width = 156,
  });

  final MusicCollection collection;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      collection.isAlbum ? 'Album' : 'Playlist',
      if (collection.ownerName != null && collection.ownerName!.isNotEmpty)
        collection.ownerName!,
    ];

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ArtworkImage(
                  imageUrl: collection.displayArtwork,
                  width: width,
                  height: width,
                  borderRadius: 16,
                  icon: collection.isAlbum
                      ? Icons.album_rounded
                      : Icons.queue_music_rounded,
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${collection.effectiveTrackCount} tracks',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              collection.title,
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
              subtitleParts.join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
