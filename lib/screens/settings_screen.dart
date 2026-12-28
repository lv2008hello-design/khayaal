import 'package:flutter/material.dart';
import 'khayaal_about.dart';
import '../controllers/app_scope.dart';
import '../core/theme/app_theme.dart';
import '../services/audio_sources/newpipe_audio_source.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Khayaal Settings')),
      body: ListenableBuilder(
        listenable: scope.player,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              Text(
                'Playback & Cache',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppTheme.primarySoft,
                    ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.divider),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.volume_up_rounded),
                      title: const Text('Default Volume'),
                      subtitle: Slider(
                        value: scope.player.volume,
                        onChanged: scope.player.setVolume,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.cached_rounded),
                      title: const Text('Clear Metadata Cache'),
                      subtitle: const Text(
                        'Audio stream URLs are never cached or saved',
                      ),
                      onTap: () async {
                        scope.sourceRegistry.clearUrlCache();
                        for (final source in scope.sourceRegistry.allSources) {
                          if (source is NewPipeAudioSource) {
                            await source.clearCache();
                          }
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Cleared cached search metadata.'),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Material(color: AppTheme.surface, borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Image.asset('assets/stitch/header_dragon.png', width: 38, height: 38, fit: BoxFit.contain, excludeFromSemantics: true),
                  title: const Text('About Khayaal'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                    builder: (_) => const KhayaalAbout())),
                )),
            ],
          );
        },
      ),
    );
  }
}
