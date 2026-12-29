import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../widgets/khayaal_chrome.dart';

class KhayaalAbout extends StatelessWidget {
  const KhayaalAbout({super.key});

  @override
  Widget build(BuildContext context) => KhayaalPage(
    settingsOpen: true,
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
      children: [
        Stack(alignment: Alignment.center, children: [
          Align(alignment: Alignment.centerLeft, child: IconButton(
            onPressed: () => Navigator.maybePop(context),
            tooltip: 'Back',
            style: IconButton.styleFrom(backgroundColor: AppTheme.surface),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          )),
          Image.asset('assets/stitch/about_title.png', width: 118, height: 42,
            fit: BoxFit.contain, semanticLabel: 'About'),
        ]),
        const SizedBox(height: 2),
        Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 365),
          child: AspectRatio(
            aspectRatio: 1.65,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(child: Image.asset('assets/stitch/about_dragon.png',
                fit: BoxFit.contain, excludeFromSemantics: true)),
              LayoutBuilder(builder: (context, constraints) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(height: constraints.maxHeight * .12),
                  Image.asset('assets/stitch/header_dragon.png',
                    height: constraints.maxHeight * .44, fit: BoxFit.contain,
                    excludeFromSemantics: true),
                  const SizedBox(height: 5),
                  const KhayaalWordmark(width: 148),
                ],
              )),
            ]),
          ),
        )),
        const Text('Every thought has a soundtrack.',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'KhayaalSerif', fontStyle: FontStyle.italic,
            color: AppTheme.textPrimary, fontSize: 17)),
        const SizedBox(height: 15),
        const Text('Behind the name', style: AppTheme.editorial),
        const SizedBox(height: 5),
        const Text(
          'Khayaal is the thought of a tune, a feeling, a memory — the moments you wish you could relive. It’s a space for music that stays with you, through every mood and every meandering thought.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 14, height: 1.42),
        ),
        const SizedBox(height: 16),
        _AboutLink(
          icon: Icons.shield_outlined, title: 'Privacy Policy',
          onTap: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('Privacy policy'),
            content: const Text('Khayaal stores favourites, playlists, listening history and preferences on this device. Online searches and playback send requests to music providers (including YouTube via NewPipeExtractor). Clear Metadata Cache in Settings clears cached search data. It does not erase your library or listening history.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
          )),
        ),
        const SizedBox(height: 8),
        _AboutLink(icon: Icons.code_rounded, title: 'Open-source Licences',
          onTap: () => showLicensePage(context: context, applicationName: 'Khayaal')),
      ],
    ),
  );
}

class _AboutLink extends StatelessWidget {
  const _AboutLink({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surface, borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: Icon(icon), title: Text(title, style: AppTheme.songTitle),
      trailing: const Icon(Icons.chevron_right), onTap: onTap,
    ),
  );
}
