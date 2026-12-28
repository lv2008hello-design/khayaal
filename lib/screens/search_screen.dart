import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import '../services/voice_search.dart'
    if (dart.library.js_interop) '../services/voice_search_web.dart';
import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../controllers/search_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../core/utils/playback_router.dart';
import '../models/track.dart';
import '../widgets/artwork_image.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/error_state_view.dart';
import '../widgets/section_header.dart';
import '../widgets/track_options_sheet.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _input = TextEditingController();

  static const List<({String label, String query, Color color})> _moods = [
    (label: 'Pop', query: 'pop songs', color: Color(0xFF8D4D44)),
    (label: 'Lo-Fi', query: 'lofi beats', color: Color(0xFF70465F)),
    (label: 'Hip-Hop', query: 'hip hop music', color: Color(0xFF813B55)),
    (label: 'Electronic', query: 'electronic music', color: Color(0xFF5E526F)),
    (label: 'Chill', query: 'chill music', color: Color(0xFF4B625D)),
    (label: 'Rock', query: 'rock songs', color: Color(0xFF78363C)),
    (label: 'Acoustic', query: 'acoustic covers', color: Color(0xFF6F6051)),
    (label: 'Jazz', query: 'jazz music', color: Color(0xFF655064)),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final query = AppScope.of(context).search.query;
    if (_input.text.isEmpty && query.isNotEmpty) _input.text = query;
  }

  @override
  void dispose() {
    if (_listening) cancelVoice();
    _input.dispose();
    super.dispose();
  }

  bool _listening = false;

  Future<void> _speak() async {
    if (_listening) {
      cancelVoice();
      return;
    }
    FocusScope.of(context).unfocus();
    final previous = _input.text;
    setState(() => _listening = true);
    try {
      final words = (await listenOnce())?.trim() ?? '';
      if (!mounted || words.isEmpty || _input.text != previous ||
          ModalRoute.of(context)?.isCurrent != true) return;
      _runQuickSearch(words);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Voice search failed. Check microphone access or type your search.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  void _runQuickSearch(String query) {
    _input.text = query;
    _input.selection = TextSelection.collapsed(offset: query.length);
    AppScope.of(context).library.rememberQuery(query);
    AppScope.of(context).search.search(query);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([scope.search, scope.library]),
            builder: (context, _) {
              final search = scope.search;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                    child: Row(
                      children: [
                        const BackButton(),
                        Expanded(
                          child: Text(
                            'Search',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.divider),
                          ),
                          child: Text(
                            scope.sourceRegistry.selectedSourceId == 'preview' ? 'Demo' : 'YouTube • Top 7',
                            style: const TextStyle(
                              color: AppTheme.primarySoft,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.search,
                      onChanged: (value) {
                        if (_listening) cancelVoice();
                        search.onQueryChanged(value);
                      },
                      onSubmitted: (value) {
                        FocusScope.of(context).unfocus();
                        scope.library.rememberQuery(value);
                        search.search(value);
                      },
                      decoration: InputDecoration(
                        hintText: _listening ? 'Listening…' : 'Find a song or artist',
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppTheme.textSecondary,
                        ),
                        suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (_input.text.isNotEmpty || search.query.isNotEmpty)
                            IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                if (_listening) cancelVoice();
                                _input.clear();
                                search.clear();
                              },
                              icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                            ),
                          if (kIsWeb || defaultTargetPlatform == TargetPlatform.android)
                            IconButton(
                              tooltip: _listening ? 'Stop listening' : 'Voice search',
                              onPressed: _speak,
                              icon: Icon(_listening ? Icons.stop_circle_rounded : Icons.mic_rounded,
                                color: _listening ? AppTheme.error : AppTheme.primarySoft),
                            ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _buildBody(context, search),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, MusicSearchController search) {
    if (search.isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppTheme.primarySoft),
            SizedBox(height: 14),
            Text(
              'Searching YouTube…',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
      );
    }

    if (search.errorMessage != null) {
      return ErrorStateView(
        title: 'Search unavailable',
        message: search.errorMessage!,
        onRetry: () => search.search(search.query),
      );
    }

    if (search.isEmptyResult) {
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        subtitle:
            'We couldn\'t find YouTube results for "${search.query}".',
        actionLabel: 'Clear search',
        onAction: () {
          _input.clear();
          search.clear();
        },
      );
    }

    final library = AppScope.of(context).library;
    if (!search.hasSearched) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          if (library.queries.isNotEmpty) ...[
            SectionHeader(title: 'Recent searches', actionLabel: 'Clear all',
              onAction: () => library.removeQuery()),
            Wrap(spacing: 8, children: [
              for (final q in library.queries)
                InputChip(label: Text(q, overflow: TextOverflow.ellipsis),
                  onPressed: () => _runQuickSearch(q),
                  onDeleted: () => library.removeQuery(q)),
            ]),
            const SizedBox(height: 18),
          ],
          Text(
            'Browse Genres & Moods',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _moods.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.85,
            ),
            itemBuilder: (context, index) {
              final mood = _moods[index];
              return InkWell(
                onTap: () => _runQuickSearch(mood.query),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        mood.color,
                        AppTheme.surfaceElevated,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Icon(
                          const [
                            Icons.auto_awesome_rounded,
                            Icons.nights_stay_outlined,
                            Icons.graphic_eq_rounded,
                            Icons.bolt_rounded,
                            Icons.spa_outlined,
                            Icons.music_note_rounded,
                            Icons.album_outlined,
                            Icons.piano_rounded,
                          ][index],
                          size: 38,
                          color: AppTheme.textPrimary.withValues(alpha: 0.24),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          mood.label,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        SectionHeader(
          title: 'Top ${search.tracks.length} Results',
          subtitle: AppScope.of(context).sourceRegistry.selectedSourceId == 'preview' ? 'Sample tracks' : 'YouTube audio only',
        ),
        ...List.generate(search.tracks.length, (index) {
          final track = search.tracks[index];
          return _SearchResultTile(
            rank: index + 1,
            track: track,
            onTap: () {
              library.rememberQuery(search.query);
              playOrOpenTrack(
              context,
              track: track,
              contextQueue: search.tracks,
              );
            },
          );
        }),
      ],
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({
    required this.rank,
    required this.track,
    required this.onTap,
  });

  final int rank;
  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([scope.library, scope.player]),
      builder: (context, _) {
        final isLiked = scope.library.isLiked(track);
        final isActive = scope.player.currentTrack?.uniqueKey == track.uniqueKey;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: Material(
            color: isActive
                ? const Color(0xFF482335)
                : AppTheme.surfaceElevated.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      child: Text(
                        '$rank',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Stack(
                      children: [
                        ArtworkImage(
                          imageUrl: track.artworkUrl,
                          width: 68,
                          height: 48,
                          borderRadius: 10,
                        ),
                        if (track.duration > Duration.zero)
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                Formatters.duration(track.duration),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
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
                              color: isActive ? AppTheme.primarySoft : AppTheme.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            track.artistName,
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
                      tooltip: isLiked ? 'Unlike' : 'Like',
                    ),
                    IconButton(
                      onPressed: () => showTrackOptionsSheet(
                        context,
                        track: track,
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
