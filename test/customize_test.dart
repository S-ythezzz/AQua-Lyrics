import 'dart:io';

import 'package:auto_lyrics_player/collection.dart';
import 'package:auto_lyrics_player/controller.dart';
import 'package:auto_lyrics_player/lyrics.dart';
import 'package:auto_lyrics_player/main.dart';
import 'package:auto_lyrics_player/play_queue.dart';
import 'package:auto_lyrics_player/settings_page.dart';
import 'package:auto_lyrics_player/settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Song song(String title) => Song(
  '/music/$title.mp3',
  title: title,
  duration: const Duration(seconds: 60),
);

Future<AppController> open(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  Settings? settings,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = AppController(
    engine: SilentEngine(),
    lyrics: MemoryLyrics(),
    settings: settings,
  );
  await app.addSongs([song('one'), song('two'), song('three')]);
  await app.saveLyrics(app.current!, [
    LyricLine('ひとり', ms: 0),
    LyricLine('second line', ms: 4000),
    LyricLine('third line', ms: 8000),
  ]);
  app.active.value = 0;
  await tester.pumpWidget(LyricsPlayerApp(app: app));
  await tester.pumpAndSettle();
  return app;
}

/// Scrolls the customize panel until [what] is on screen.
Future<void> reach(WidgetTester tester, Finder what) async {
  await tester.scrollUntilVisible(
    what,
    200,
    scrollable: find.descendant(
      of: find.byType(CustomizePanel),
      matching: find.byType(Scrollable),
    ),
  );
  // Built is not yet shown: a list builds a little beyond its edge.
  await tester.ensureVisible(what);
  await tester.pumpAndSettle();
}

void main() {
  test('the choices are kept between runs, and bad ones are ignored', () async {
    final dir = await Directory.systemTemp.createTemp('aqua');
    addTearDown(() => dir.delete(recursive: true));
    final first = await Settings.load(dir);
    first.update(() {
      first.theme = ThemeMode.dark;
      first.accent = Accent.mint;
      first.lyricsScale = 1.3;
      first.shuffle = true;
      first.repeat = Repeat.one;
    });
    await first.save();
    final again = await Settings.load(dir);
    expect(again.theme, ThemeMode.dark);
    expect(again.accent, Accent.mint);
    expect(again.lyricsScale, 1.3);
    expect((again.shuffle, again.repeat), (true, Repeat.one));

    await File('${dir.path}/settings.json').writeAsString(
      '{"theme": "purple", "lyricsScale": 99, "compact": "yes"}',
    );
    final odd = await Settings.load(dir);
    expect(odd.theme, ThemeMode.system);
    expect(odd.lyricsScale, 1.6);
    expect(odd.compact, isFalse);
    await File('${dir.path}/settings.json').writeAsString('not json');
    expect((await Settings.load(dir)).accent, Accent.sakura);
  });

  testWidgets('the shuffle and repeat buttons change the modes', (
    tester,
  ) async {
    final app = await open(tester);
    expect(find.byTooltip('Shuffle off'), findsOneWidget);
    await tester.tap(find.byTooltip('Shuffle off'));
    await tester.pumpAndSettle();
    expect(app.shuffle, isTrue);
    expect(find.byTooltip('Shuffle on'), findsOneWidget);

    for (final (tip, mode) in [
      ('Repeat off', Repeat.all),
      ('Repeat all', Repeat.one),
      ('Repeat this song', Repeat.off),
    ]) {
      await tester.tap(find.byTooltip(tip));
      await tester.pumpAndSettle();
      expect(app.repeat, mode);
    }
    expect(app.settings.shuffle, isTrue, reason: 'remembered');
  });

  testWidgets('S and R work from the keyboard', (tester) async {
    final app = await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect((app.shuffle, app.repeat), (true, Repeat.all));
  });

  testWidgets('the customize panel changes the look at once', (tester) async {
    final app = await open(tester);
    await tester.tap(find.byTooltip('Customize'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(app.settings.theme, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('Customize'))).brightness,
      Brightness.dark,
    );

    // Three lines show only the neighbours; the whole song shows all.
    expect(find.text('third line'), findsNothing);
    await reach(tester, find.text('Whole song'));
    await tester.tap(find.text('Whole song'));
    await tester.pumpAndSettle();
    expect(find.text('third line'), findsOneWidget);

    expect(find.text('hitori'), findsOneWidget);
    await reach(tester, find.text('Show the pronunciation'));
    await tester.tap(find.text('Show the pronunciation'));
    await tester.pumpAndSettle();
    expect(find.text('hitori'), findsNothing);
    // The original writing cannot be hidden as well.
    await tester.tap(find.text('Show the original writing'));
    await tester.pumpAndSettle();
    expect(app.settings.showRoman, isTrue);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(app.settings.theme, ThemeMode.system);
    expect(app.settings.lyricsStyle, LyricsStyle.threeLines);
  });

  testWidgets('the library can be hidden and moved', (tester) async {
    final app = await open(tester);
    expect(find.text('Search title or artist'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide library'));
    await tester.pumpAndSettle();
    expect(find.text('Search title or artist'), findsNothing);
    app.settings.update(() {
      app.settings.showLibrary = true;
      app.settings.libraryOnRight = true;
    });
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Search title or artist')).dx,
      greaterThan(640),
    );
  });

  testWidgets('a phone has a customize tab', (tester) async {
    final app = await open(tester, size: const Size(360, 700));
    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    expect(find.text('Accent colour'), findsOneWidget);
    await tester.tap(find.byTooltip('Violet'));
    await tester.pumpAndSettle();
    expect(app.settings.accent, Accent.violet);
  });
}
