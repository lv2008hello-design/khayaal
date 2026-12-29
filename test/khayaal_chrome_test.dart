import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/theme/app_theme.dart';
import 'package:music_app/widgets/khayaal_chrome.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('The selected navigation tab is gray and tab taps still work',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: const DefaultTabController(
        length: 4,
        child: Scaffold(body: Column(children: [KhayaalTabBar()])),
      ),
    ));
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect((tabBar.indicator as BoxDecoration).color, AppTheme.selectedSurface);
    expect(AppTheme.selectedSurface, const Color(0xFF292B30));
    await tester.tap(find.text('Downloads'));
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 1);
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 3);
  });

  test('The bundled brand and About artwork are available', () async {
    for (final path in [
      'assets/stitch/header_dragon.png',
      'assets/stitch/khayaal_wordmark.png',
      'assets/stitch/about_title.png',
      'assets/stitch/about_dragon.png',
    ]) {
      final bytes = await rootBundle.load(path);
      expect(bytes.lengthInBytes, greaterThan(100), reason: path);
    }
  });
}
