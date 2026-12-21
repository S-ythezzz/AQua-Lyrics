import 'dart:io';

import 'package:auto_lyrics_player/collection.dart';
import 'package:auto_lyrics_player/controller.dart';
import 'package:auto_lyrics_player/library.dart';
import 'package:auto_lyrics_player/lyrics.dart';
import 'package:auto_lyrics_player/main.dart';
import 'package:auto_lyrics_player/search.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Song song(String title, {String artist = '', int seconds = 60}) => Song(
  '/music/$title.mp3',
  title: title,
  artist: artist,
  duration: Duration(seconds: seconds),
);

Future<AppController> open(
  WidgetTester tester,
  Size size,
  SilentEngine engine,
  List<Song> songs,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = AppController(engine: engine, lyrics: MemoryLyrics());
  await app.addSongs(songs);
  await tester.pumpWidget(LyricsPlayerApp(app: app));
  await tester.pumpAndSettle();
  return app;
}

void main() {
  test('songs can be sorted, and the order is remembered', () {
    final c = Collection()
      ..add([
        song('b', artist: 'x', seconds: 30),
        song('A', artist: 'z', seconds: 10),
        song('c', artist: 'y', seconds: 20),
      ]);
    List<String> titles() => [for (final s in c.view(null)) s.title];
    expect(titles(), ['b', 'A', 'c']);
    c.sort = SortBy.title;
    expect(titles(), ['A', 'b', 'c']);
    c.sort = SortBy.artist;
    expect(titles(), ['b', 'c', 'A']);
    c.sort = SortBy.length;
    c.reversed = true;
    expect(titles(), ['b', 'c', 'A']);
    final again = Collection.fromJson(c.toJson());
    expect((again.sort, again.reversed), (SortBy.length, true));
  });

  test('a folder import finds audio in every subfolder', () async {
    final dir = await Directory.systemTemp.createTemp('alp');
    addTearDown(() => dir.delete(recursive: true));
    await Directory('${dir.path}/album').create();
    for (final name in ['one.MP3', 'album/two.flac', 'cover.jpg', 'notes']) {
      await File('${dir.path}/$name').writeAsString('');
    }
    final found = await audioFilesIn(dir.path);
    expect(found.map((p) => p.split(RegExp(r'[/\\]')).last).toSet(), {
      'one.MP3',
      'two.flac',
    });
  });

  test('a line can be retimed alone or with the rest', () {
    final lines = [
      LyricLine('a', ms: 1000),
      LyricLine('b', ms: 2000),
      LyricLine('c', ms: 3000),
    ];
    expect(retimed(lines, 1, 2500).map((l) => l.ms), [1000, 2500, 3000]);
    expect(shiftedFrom(lines, 1, 2500).map((l) => l.ms), [1000, 2500, 3500]);
  });

  test('search results lose repeats and karaoke, best first', () {
    LyricsChoice found(
      String title,
      int seconds, {
      String artist = 'Band',
      String? words = 'words',
    }) => LyricsChoice(
      title: title,
      artist: artist,
      source: 'Test',
      duration: Duration(seconds: seconds),
      preview: words == null ? null : [LyricLine(words, ms: 0)],
      fetch: () async => [],
    );
    final result = tidy(
      [
        found('Other', 90),
        found('Song', 200),
        found('Song (Official)', 201, artist: 'Band (バンド)'),
        found('Song', 200, words: null),
        found('Song Instrumental', 200),
        found('Song', 200, words: '歌詞'),
      ],
      query: 'Band Song',
      length: const Duration(seconds: 200),
    );
    // The unseen result joins the original writing, not the romanised copies.
    expect(result.map((c) => (c.title, c.copies)), [
      ('Song', 2),
      ('Song', 2),
      ('Other', 1),
    ]);
    expect(scriptOf(result.first.preview), 'Chinese');
  });

  testWidgets('the player answers the keyboard, but not while typing', (
    tester,
  ) async {
    final engine = SilentEngine();
    final app = await open(tester, const Size(1280, 800), engine, [
      song('one'),
      song('two'),
    ]);
    app.duration.value = const Duration(seconds: 60);
    Future<void> press(LogicalKeyboardKey key, {bool control = false}) async {
      if (control) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      }
      await tester.sendKeyEvent(key);
      if (control) {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      }
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.space);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    expect(engine.toggled, 1);
    expect(engine.position, const Duration(seconds: 10));
    expect(engine.volume, 95);
    await press(LogicalKeyboardKey.keyM);
    expect(engine.volume, 0);
    await press(LogicalKeyboardKey.arrowRight, control: true);
    expect(app.current?.title, 'two');

    await press(LogicalKeyboardKey.keyF, control: true);
    await press(LogicalKeyboardKey.space);
    expect(engine.toggled, 1, reason: 'the search box keeps its keys');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.space);
    expect(engine.toggled, 2);

    await press(LogicalKeyboardKey.f1);
    expect(find.text('Keyboard controls'), findsOneWidget);
    await press(LogicalKeyboardKey.space);
    expect(engine.toggled, 2, reason: 'a dialog is open');
  });

  for (final (name, size) in [
    ('PC', const Size(1280, 800)),
    ('phone', const Size(360, 700)),
  ]) {
    testWidgets('removes many songs at once on a $name screen', (tester) async {
      final app = await open(tester, size, SilentEngine(), [
        song('one'),
        song('two'),
        song('three'),
      ]);
      await tester.tap(find.byTooltip('Select songs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('two'));
      await tester.tap(find.text('three'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove selected from library'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(app.collection.songs.map((s) => s.title), ['one']);
      expect(find.text('2 selected'), findsNothing);
    });
  }

  testWidgets('a right click retimes a line', (tester) async {
    final app = await open(tester, const Size(1280, 800), SilentEngine(), [
      song('one'),
    ]);
    await app.saveLyrics(app.current!, [
      LyricLine('first', ms: 0),
      LyricLine('second', ms: 4000),
    ]);
    app.active.value = 0;
    await tester.pumpAndSettle();
    app.position.value = const Duration(seconds: 6);
    await tester.tap(find.text('second'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('This line starts at 0:06.00'));
    await tester.pumpAndSettle();
    expect(app.lines.map((l) => l.ms), [0, 6000]);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.lines.map((l) => l.ms), [0, 4000]);
  });
}
