import 'dart:io';

import 'package:auto_lyrics_player/collection.dart';
import 'package:auto_lyrics_player/controller.dart';
import 'package:auto_lyrics_player/library.dart';
import 'package:auto_lyrics_player/lyrics.dart';
import 'package:auto_lyrics_player/main.dart';
import 'package:auto_lyrics_player/web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Song song(String name) => Song('/music/$name.mp3', title: name, artist: 'Band');

void main() {
  test('library and playlists can be created, edited and removed', () {
    final c = Collection();
    expect(c.add([song('one'), song('two')]).length, 2);
    expect(c.add([song('one')]), isEmpty);

    final list = c.createPlaylist(' Favourites ');
    c.addToPlaylist(list, c.songs.first);
    c.addToPlaylist(list, c.songs.first);
    expect(list.name, 'Favourites');
    expect(c.view(list).map((s) => s.title), ['one']);

    c.edit(c.songs.first, title: 'First', artist: 'Solo');
    expect(c.view(null, 'solo').single.title, 'First');
    c.edit(c.songs.first, title: '  ', artist: 'Solo');
    expect(c.songs.first.title, 'First');

    c.remove(c.songs.first);
    expect(list.paths, isEmpty);
    c.deletePlaylist(list);
    expect(c.playlists, isEmpty);
  });

  test('the library survives a restart and keeps a damaged file', () async {
    final dir = await Directory.systemTemp.createTemp('alp');
    addTearDown(() => dir.delete(recursive: true));
    final c = Collection()..add([song('one')]);
    c.addToPlaylist(c.createPlaylist('Mix'), c.songs.first);
    await c.save(dir);
    await c.save(dir);

    final again = await Collection.load(dir);
    expect(again.songs.single.title, 'one');
    expect(again.playlists.single.paths, ['/music/one.mp3']);

    await File('${dir.path}/library.json').writeAsString('{not json');
    expect((await Collection.load(dir)).songs, isEmpty);
    expect(File('${dir.path}/library.json.broken').existsSync(), isTrue);
  });

  test('removing the playing song stops it', () async {
    final engine = SilentEngine();
    final app = AppController(engine: engine, lyrics: MemoryLyrics());
    await app.addSongs([song('one'), song('two')]);
    expect(app.current?.title, 'one');
    await app.removeSong(app.current!);
    expect(app.current, isNull);
    expect(engine.stopped, isTrue);
  });

  test('saved lyrics can be replaced and deleted', () async {
    final store = MemoryLyrics();
    final app = AppController(engine: SilentEngine(), lyrics: store);
    await app.addSongs([song('one')]);
    await app.saveLyrics(app.current!, [LyricLine('hello', ms: 0)]);
    expect(app.lines.single.text, 'hello');
    await app.saveLyrics(app.current!, []);
    expect(store.saved, isEmpty);
    expect(app.lines, isEmpty);
  });

  for (final (name, size) in [
    ('PC', const Size(1280, 800)),
    ('phone', const Size(360, 700)),
  ]) {
    testWidgets('fits a $name screen and edits songs and lines', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = AppController(engine: SilentEngine(), lyrics: MemoryLyrics());
      await app.addSongs([song('A very long song title ' * 4)]);
      await app.saveLyrics(app.current!, [LyricLine('first line', ms: 0)]);
      await app.createPlaylist('Mix');
      await tester.pumpWidget(LyricsPlayerApp(app: app));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Song options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit details'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'New',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.current!.title, 'New');

      if (name == 'phone') {
        await tester.tap(find.text('Lyrics'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Edit lyrics'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add line'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Lyrics'),
        'second line',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(app.lines.map((l) => l.text), ['first line', 'second line']);
    });
  }

  testWidgets('shows only the previous, current and next line', (tester) async {
    final app = AppController(engine: SilentEngine(), lyrics: MemoryLyrics());
    await app.addSongs([song('one')]);
    await app.saveLyrics(app.current!, [
      for (var i = 0; i < 5; i++) LyricLine('line $i', ms: i * 1000),
    ]);
    app.active.value = -1;
    await tester.pumpWidget(LyricsPlayerApp(app: app));
    await tester.pumpAndSettle();

    void expectShown(List<int> shown) {
      for (var i = 0; i < 5; i++) {
        expect(
          find.text('line $i'),
          shown.contains(i) ? findsOneWidget : findsNothing,
          reason: 'line $i',
        );
      }
    }

    expectShown([0]);
    for (final (active, shown) in [
      (0, [0, 1]),
      (2, [1, 2, 3]),
      (4, [3, 4]),
    ]) {
      app.active.value = active;
      await tester.pumpAndSettle();
      expectShown(shown);
    }
  });

  testWidgets('moves all timing to where the singing starts', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryLyrics();
    final app = AppController(engine: SilentEngine(), lyrics: store);
    await app.addSongs([song('one')]);
    await app.saveLyrics(app.current!, [
      LyricLine('', ms: 0),
      LyricLine('first', ms: 1000),
      LyricLine('second', ms: 4000),
    ]);
    await tester.pumpWidget(LyricsPlayerApp(app: app));
    await tester.tap(find.text('Lyrics'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lyrics options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix timing'));
    await tester.pumpAndSettle();

    app.position.value = const Duration(seconds: 19);
    await tester.tap(find.text('First line starts now'));
    await tester.pumpAndSettle();
    expect(app.lines.map((l) => l.ms), [18000, 19000, 22000]);
    await tester.tap(find.text('0.5 s later'));
    await tester.pumpAndSettle();
    expect(app.lines.map((l) => l.ms), [18500, 19500, 22500]);
  });

  testWidgets('retries a failed lookup and takes a searched result', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryLyrics()..failure = Unreachable('lyrics');
    final app = AppController(engine: SilentEngine(), lyrics: store);
    await app.addSongs([song('one')]);
    await tester.pumpWidget(LyricsPlayerApp(app: app));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    store.failure = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No lyrics found'), findsOneWidget);

    store.choices = [
      LyricsChoice(
        title: 'Found song',
        artist: 'Band',
        source: 'Test',
        fetch: () async => [LyricLine('found line', ms: 0)],
      ),
    ];
    await tester.tap(find.text('Search online'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Found song'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use these lyrics'));
    await tester.pumpAndSettle();
    expect(app.lines.single.text, 'found line');
  });
}
