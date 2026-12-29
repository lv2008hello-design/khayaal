import 'player_screen.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import '../services/voice_search.dart'
    if (dart.library.js_interop) '../services/voice_search_web.dart';
import 'package:flutter/material.dart';
import '../controllers/app_scope.dart';
import '../controllers/search_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/playback_router.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/error_state_view.dart';
import '../widgets/section_header.dart';
import '../widgets/mini_player.dart';
import '../widgets/track_tile.dart';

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
      resizeToAvoidBottomInset: true,
      body: SafeArea(child: Column(children: [
        Expanded(child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
        child: ListenableBuilder(
            listenable: Listenable.merge([scope.search, scope.library]),
            builder: (context, _) {
              final search = scope.search;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
                    child: Row(
                      children: [
                        const BackButton(),
                        Expanded(
                          child: Text(
                            'Search',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        if (kIsWeb || defaultTargetPlatform == TargetPlatform.android)
                          IconButton(
                            tooltip: _listening ? 'Stop listening' : 'Voice search',
                            onPressed: _speak,
                            style: IconButton.styleFrom(backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white),
                            icon: Icon(_listening ? Icons.stop_circle_rounded : Icons.mic_rounded,
                              color: _listening ? AppTheme.error : Colors.white),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _input,
                      autofocus: true,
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
                        suffixIcon: _input.text.isNotEmpty || search.query.isNotEmpty
                            ? IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                if (_listening) cancelVoice();
                                _input.clear();
                                search.clear();
                              },
                              icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                            ) : null,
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
        )),
        if (MediaQuery.viewInsetsOf(context).bottom == 0) const MiniPlayer(),
      ])),
    );
  }

  Widget _buildBody(BuildContext context, MusicSearchController search) {
    if (search.isLoading) {
      return Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/stitch/searching.png', width: 132, height: 132,
              excludeFromSemantics: true),
          const SizedBox(height: 12),
          const Text('Finding your next Khayaal...',
              style: TextStyle(color: AppTheme.textSecondary)),
        ]),
      ));
    }

    if (search.errorMessage != null) {
      return SingleChildScrollView(child: ErrorStateView(
        title: 'Search unavailable',
        message: search.errorMessage!,
        onRetry: () => search.search(search.query),
      ));
    }

    if (search.isEmptyResult) {
      return SingleChildScrollView(child: EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'Some melodies are yet to be found.',
        subtitle:
            'We couldn\'t find any songs for "${search.query}".',
        actionLabel: 'Clear search',
        onAction: () {
          _input.clear();
          search.clear();
        },
      ));
    }

    final library = AppScope.of(context).library;
    if (!search.hasSearched) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        SectionHeader(
          title: 'Top ${search.tracks.length} results',
          subtitle: AppScope.of(context).sourceRegistry.selectedSourceId == 'preview' ? 'Sample tracks' : 'Audio tracks',
        ),
        ...List.generate(search.tracks.length, (index) {
          final track = search.tracks[index];
          return TrackTile(
            track: track,
            onTap: () {
              library.rememberQuery(search.query);
              playOrOpenTrack(
              context,
              track: track,
              contextQueue: search.tracks,
              );
              if (track.canStream) PlayerScreen.open(context);
            },
          );
        }),
      ],
    );
  }
}
