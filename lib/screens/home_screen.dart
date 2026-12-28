import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../core/utils/playback_router.dart';
import '../models/music_collection.dart';
import '../models/track.dart';
import '../widgets/artwork_image.dart';
import '../widgets/collection_card.dart';
import '../widgets/error_state_view.dart';
import '../widgets/shimmer_placeholder.dart';
import '../widgets/track_options_sheet.dart';
import 'collection_detail_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    // Playback position ticks should not rebuild the entire home feed.
    return ListenableBuilder(
      listenable: Listenable.merge([scope.home, scope.library]),
      builder: (context, _) {
        final home = scope.home;
        final recent = List<Track>.of(scope.library.recent);
        final recommended = home.recommendedTracks;
        final trending = home.popularTracks;
        final hour = DateTime.now().hour;
        return RefreshIndicator(
          color: AppTheme.primarySoft,
          backgroundColor: AppTheme.surfaceElevated,
          onRefresh: () => home.load(refresh: true),
          child: CustomScrollView(
            key: const PageStorageKey('home'),
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(hour < 5 || hour >= 21 ? 'LATE NIGHT LISTENING' :
                    hour < 12 ? 'MORNING LISTENING' :
                    hour < 17 ? 'AFTERNOON LISTENING' : 'EVENING LISTENING',
                    style: const TextStyle(color: AppTheme.primarySoft,
                      fontWeight: FontWeight.w700, fontSize: 10, letterSpacing: 2)),
                  const SizedBox(height: 8),
                  Text(Formatters.greetingForHour(hour),
                    style: AppTheme.editorial.copyWith(fontSize: 27)),
                ]),
              )),
              SliverToBoxAdapter(child: _FeedHeading(
                title: 'Recently Played',
                action: PopupMenuButton<String>(
                  tooltip: 'Listening history',
                  onSelected: (_) => scope.library.removePlay(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'clear', child: Text('Clear listening history')),
                  ],
                  child: Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('${recent.length} tracks',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12))),
                ),
              )),
              if (recent.isEmpty)
                const SliverToBoxAdapter(child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text('Songs you play will appear here.',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                ))
              else
                SliverToBoxAdapter(child: SizedBox(height: 216 + (MediaQuery.textScalerOf(context).scale(26) - 26).clamp(0.0, 100.0).toDouble(),
                  child: ListView.separated(
                    key: const PageStorageKey('stitch-recent'),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: recent.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final track = recent[index];
                      return _RecentCard(track: track,
                        onTap: () => scope.player.playTrack(track, contextQueue: recent),
                        onRemove: () => scope.library.removePlay(track));
                    },
                  ),
                )),
              if (home.isLoading && home.isEmpty)
                const SliverToBoxAdapter(child: Padding(
                  padding: EdgeInsets.only(top: 12), child: HomeLoadingSkeleton()))
              else if (home.errorMessage != null && home.isEmpty)
                SliverFillRemaining(hasScrollBody: false, child: ErrorStateView(
                  title: 'Could not load music feed', message: home.errorMessage!,
                  onRetry: () => home.load(refresh: true)))
              else ...[
                if (home.errorMessage != null)
                  SliverToBoxAdapter(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      Expanded(child: Text(home.errorMessage!,
                        style: const TextStyle(color: AppTheme.error))),
                      TextButton(onPressed: () => home.load(refresh: true), child: const Text('Retry')),
                    ]),
                  )),
                if (recommended.isNotEmpty) ..._section(context, 'Recommended', recommended),
                if (trending.isNotEmpty) ..._section(context, 'Trending Now', trending),
                if (home.featuredPlaylists.isNotEmpty) ...[
                  const SliverToBoxAdapter(child: _FeedHeading(title: 'Featured Playlists')),
                  SliverToBoxAdapter(child: SizedBox(height: 214,
                    child: ListView.separated(scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: home.featuredPlaylists.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 14),
                      itemBuilder: (context, index) {
                        final collection = home.featuredPlaylists[index];
                        return CollectionCard(collection: collection, onTap: () =>
                          Navigator.push(context, MaterialPageRoute<void>(
                            builder: (_) => CollectionDetailScreen(collection: collection))));
                      },
                    ),
                  )),
                ],
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _section(BuildContext context, String title, List<Track> tracks) => [
    SliverToBoxAdapter(child: _FeedHeading(title: title, action: TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
        builder: (_) => CollectionDetailScreen(collection: MusicCollection(
          id: 'feed_${title.toLowerCase().replaceAll(' ', '_')}',
          sourceId: 'local_view', title: title, ownerName: 'Khayaal Feed',
          tracks: tracks, trackCount: tracks.length,
        )),
      )),
      child: const Text('See all', style: TextStyle(color: AppTheme.primarySoft, fontSize: 12)),
    ))),
    SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 20),
      sliver: SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (context, index) => _FeedTrackRow(number: index + 1, track: tracks[index],
          onTap: () => playOrOpenTrack(context, track: tracks[index], contextQueue: tracks)),
      ),
    ),
  ];
}

class _FeedHeading extends StatelessWidget {
  const _FeedHeading({required this.title, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 13, 20, 8),
    child: Row(children: [
      Expanded(child: Text(title, style: AppTheme.editorial)),
      if (action != null) action!,
    ]),
  );
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.track, required this.onTap, required this.onRemove});
  final Track track;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) => SizedBox(width: 158,
    child: Material(
      color: AppTheme.surface, elevation: 7, shadowColor: Colors.black, borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, onLongPress: () => showTrackOptionsSheet(context, track: track),
        child: Padding(padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              ArtworkImage(imageUrl: track.artworkUrl, width: 134, height: 134, borderRadius: 10),
              Positioned(right: 2, top: 2, child: PopupMenuButton<String>(
                tooltip: 'Track options',
                icon: const Icon(Icons.more_horiz, size: 20, color: Colors.white),
                onSelected: (value) {
                  if (value == 'remove') {
                    onRemove();
                  } else {
                    showTrackOptionsSheet(context, track: track);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'options', child: Text('More options')),
                  PopupMenuItem(value: 'remove', child: Text('Remove from history')),
                ],
              )),
            ]),
            const SizedBox(height: 9),
            Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            const SizedBox(height: 4),
            Text(track.artistName, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
          ]),
        ),
      ),
    ),
  );
}

class _FeedTrackRow extends StatelessWidget {
  final int number;
  const _FeedTrackRow({required this.number, required this.track, required this.onTap});
  final Track track;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(color: number == 1 ? const Color(0xff16171a) : AppTheme.surface, elevation: 5, shadowColor: Colors.black, borderRadius: BorderRadius.circular(23),
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12),
        child: Padding(padding: const EdgeInsets.fromLTRB(9, 8, 3, 8),
          child: Row(children: [
            SizedBox(width: 28, child: Text('$number', textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11))),
            ArtworkImage(imageUrl: track.artworkUrl, width: 44, height: 44, borderRadius: 17),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
              const SizedBox(height: 4),
              Text(track.isUnsupportedSource ? 'Unavailable' : track.artistName,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ])),
            if (track.duration > Duration.zero)
              Text(Formatters.duration(track.duration),
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
            IconButton(tooltip: 'More options',
              onPressed: () => showTrackOptionsSheet(context, track: track),
              icon: const Icon(Icons.more_vert_rounded, size: 19, color: AppTheme.textSecondary)),
          ]),
        ),
      ),
    ),
  );
}
