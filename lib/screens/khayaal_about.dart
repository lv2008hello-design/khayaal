import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';


class KhayaalAbout extends StatelessWidget {
  const KhayaalAbout({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff090a0f),
    body: SafeArea(child: ListView(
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
        const SizedBox(height: 16),
        Image.asset('assets/stitch/header_dragon.png', height: 78, fit: BoxFit.contain,
          excludeFromSemantics: true),
        const Text('KHAYAAL', textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'KhayaalSerif', color: Colors.white,
            fontSize: 30, letterSpacing: 6)),
        const SizedBox(height: 5),
        const Text('Every thought has a soundtrack.', textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'KhayaalSerif', fontStyle: FontStyle.italic,
            fontSize: 16, color: Colors.white)),
        const SizedBox(height: 22),
        const Text('Behind the name', style: AppTheme.editorial),
        const _Paragraph('Khayaal means a thought, an imagination, a feeling that quietly lives within us. Music gives these unspoken thoughts a voice, turning emotions into melodies and moments into memories.'),
        const _Paragraph('Some songs remind us of people, some take us back to places, and some make us feel things we never knew how to express. Khayaal is named after those wandering thoughts, forgotten moments and feelings that music brings back to life.'),
        const SizedBox(height: 12),
        const Text('About Khayaal', style: AppTheme.editorial),
        const _Paragraph('In a world that never stops moving, Khayaal invites you to pause, put on your headphones and lose yourself in the melodies you love.'),
        const _Paragraph('Somewhere between the first note and the last, we find pieces of ourselves. Khayaal is dedicated to those beautiful moments when a song becomes a feeling, a melody becomes a memory, and the world feels a little more like home.'),
        const SizedBox(height: 18),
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
    )),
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

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 7, bottom: 7),
    child: Text(text, style: const TextStyle(fontFamily: 'KhayaalSerif',
      color: Color(0xfff6f5f2), fontSize: 14, height: 1.29, letterSpacing: .2)),
  );
}
