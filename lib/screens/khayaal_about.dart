import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class KhayaalAbout extends StatelessWidget {
  const KhayaalAbout({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(centerTitle: true, title: const Text('About',
      style: TextStyle(fontFamily: 'KhayaalSerif', fontSize: 22))),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: ListView(padding: const EdgeInsets.fromLTRB(22, 0, 22, 36), children: [
        Container(
          height: 190, alignment: Alignment.center,
          decoration: const BoxDecoration(gradient: RadialGradient(
            radius: .75, colors: [Color(0xff344156), Color(0x00121416)])),
          child: Image.asset('assets/stitch/header_dragon.png',
            width: 156, height: 156, fit: BoxFit.contain, excludeFromSemantics: true)),
        const Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('KHAYAAL',
          style: TextStyle(fontFamily: 'KhayaalSerif', fontSize: 31,
            letterSpacing: 9, color: AppTheme.textPrimary)))),
        const SizedBox(height: 6),
        const Text('Every thought has a soundtrack.', textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'KhayaalSerif', fontStyle: FontStyle.italic,
            color: AppTheme.textSecondary, fontSize: 16)),
        const SizedBox(height: 24),
        for (final section in const [
          ('Behind the name', 'Khayaal is the thought of someone you miss, the memories you wish you could relive, and the feelings you never found the courage to express. Sometimes, words fall short, but a song understands everything you leave unsaid.'),
          ('The app', 'Khayaal is a space for the music you return to. Build playlists, rediscover favourites and keep your music library together.'),
        ]) ...[
          const Divider(color: AppTheme.divider),
          const SizedBox(height: 10),
          Text(section.$1, style: const TextStyle(fontFamily: 'KhayaalSerif',
            color: AppTheme.textPrimary, fontSize: 23)),
          const SizedBox(height: 8),
          Text(section.$2, style: const TextStyle(fontSize: 15, height: 1.5,
            color: AppTheme.textSecondary)),
          const SizedBox(height: 18),
        ],
        const Divider(color: AppTheme.divider),
        ListTile(contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.shield_outlined), title: const Text('Privacy policy'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDialog<void>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('Privacy policy'),
            content: const Text('Khayaal stores favourites, playlists, listening history and preferences on this device. Online searches and playback send requests to music providers. Clear Metadata Cache in Settings clears cached search data. It does not erase your library or listening history.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
          ))),
        const Divider(color: AppTheme.divider),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.code_rounded),
          title: const Text('Open-source licences'), trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(context: context, applicationName: 'Khayaal')),
      ]),
    ))),
  );
}
