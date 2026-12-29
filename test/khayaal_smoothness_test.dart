import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/widgets/selected_listenable_builder.dart';

class _PlaybackModel extends ChangeNotifier {
  int position = 0;
  bool playing = false;
  bool get isObserved => hasListeners;

  void tick() {
    position++;
    notifyListeners();
  }

  void toggle() {
    playing = !playing;
    notifyListeners();
  }
}

void main() {
  testWidgets('Position ticks do not rebuild unrelated playback controls', (tester) async {
    final player = _PlaybackModel();
    int builds = 0;
    await tester.pumpWidget(MaterialApp(
      home: SelectedListenableBuilder<bool>(
        listenable: player,
        select: () => player.playing,
        builder: (context, playing, _) {
          builds++;
          return Text(playing ? 'Playing' : 'Paused');
        },
      ),
    ));
    expect(builds, 1);
    for (var i = 0; i < 20; i++) {
      player.tick();
      await tester.pump();
    }
    expect(builds, 1);
    player.toggle();
    await tester.pump();
    expect(builds, 2);
    expect(find.text('Playing'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(player.isObserved, isFalse);
    player.dispose();
  });

  testWidgets('Replacing a controller detaches the previous listener', (tester) async {
    final first = _PlaybackModel();
    final second = _PlaybackModel()..toggle();
    Widget build(_PlaybackModel model) => MaterialApp(
      home: SelectedListenableBuilder<bool>(
        listenable: model,
        select: () => model.playing,
        builder: (context, playing, _) => Text(playing ? 'Playing' : 'Paused'),
      ),
    );

    await tester.pumpWidget(build(first));
    await tester.pumpWidget(build(second));
    expect(first.isObserved, isFalse);
    expect(find.text('Playing'), findsOneWidget);
    second.toggle();
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(second.isObserved, isFalse);
    first.dispose();
    second.dispose();
  });
}
