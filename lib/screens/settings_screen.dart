import '../widgets/offline_files.dart' show recentAudio;
import '../services/artwork_cache.dart';
import 'package:flutter/material.dart';
import 'khayaal_about.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../services/audio_sources/newpipe_audio_source.dart';
import '../widgets/khayaal_chrome.dart';
import '../widgets/selected_listenable_builder.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return KhayaalPage(
      settingsOpen: true,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        children: [
          Row(children: [
            const BackButton(),
            Expanded(child: Text('Settings', style: Theme.of(context).textTheme.headlineMedium)),
          ]),
          const SizedBox(height: 12),
          _SettingsCard(child: SelectedListenableBuilder<double>(
            listenable: scope.player,
            select: () => scope.player.volume,
            builder: (context, volume, _) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Padding(padding: EdgeInsets.only(top: 3),
                  child: Icon(Icons.volume_up_rounded, size: 25)),
                const SizedBox(width: 15),
                Expanded(child: Column(children: [
                  Row(children: [
                    const Expanded(child: Text('Default Volume', style: AppTheme.songTitle)),
                    Text('${(volume * 100).round()}%', style: AppTheme.songDetails),
                  ]),
                  Slider(value: volume, onChanged: scope.player.setVolume),
                ])),
              ]),
            ),
          )),
          const SizedBox(height: 12),
          _SettingsCard(child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            leading: const Icon(Icons.storage_rounded, size: 26),
            title: const Text('Cache management', style: AppTheme.songTitle),
            subtitle: ListenableBuilder(
              listenable: Listenable.merge([artworkCache.size, artworkCache.restricted,
                  recentAudio.bytes, recentAudio.count, recentAudio.restricted]),
              builder: (context, _) => Text(
                'Temporary audio: ${recentAudio.count.value} songs · '
                '${(recentAudio.bytes.value / 1000000).toStringAsFixed(1)} / 500 MB\n'
                'Artwork: ${(artworkCache.size.value / 1000000).toStringAsFixed(1)} / 500 MB\n'
                'Cleared after 7 unused days. '
                '${artworkCache.restricted.value || recentAudio.restricted.value ? "New caching paused. " : ""}Downloads protected.',
                style: AppTheme.songDetails),
            ),
            trailing: const Icon(Icons.delete_outline_rounded),
            onTap: () async {
              final clear = await showDialog<bool>(context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear cache?'),
                  content: const Text('Remove temporary audio, artwork and song metadata. Downloads, playlists and favourites will stay on this device.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear cache')),
                  ],
                ));
              if (clear != true || !context.mounted) return;
              try {
                await recentAudio.maintain(clear: true);
                await artworkCache.maintain(clear: true);
              scope.sourceRegistry.clearUrlCache();
              for (final source in scope.sourceRegistry.allSources) {
                if (source is NewPipeAudioSource) await source.clearCache();
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Cache cleared. Downloads preserved.')));
              }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Could not clear all cached files. Try again.')));
                }
              }
            },
          )),
          const SizedBox(height: 12),
          _SettingsCard(child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            leading: Image.asset('assets/stitch/header_dragon.png',
              width: 38, height: 38, fit: BoxFit.contain, excludeFromSemantics: true),
            title: const Text('About Khayaal', style: AppTheme.songTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => const KhayaalAbout())),
          )),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surface, borderRadius: BorderRadius.circular(17),
    clipBehavior: Clip.antiAlias, child: child,
  );
}
