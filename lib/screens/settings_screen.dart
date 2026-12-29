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
            title: const Text('Clear Metadata Cache', style: AppTheme.songTitle),
            subtitle: const Padding(padding: EdgeInsets.only(top: 5),
              child: Text('Remove cached song details and refresh metadata. Audio stream URLs are never cached or saved.',
                style: AppTheme.songDetails)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              scope.sourceRegistry.clearUrlCache();
              for (final source in scope.sourceRegistry.allSources) {
                if (source is NewPipeAudioSource) await source.clearCache();
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Cleared cached search metadata.')));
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
