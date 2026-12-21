import 'dart:math';

import 'package:auto_lyrics_player/collection.dart';
import 'package:auto_lyrics_player/controller.dart';
import 'package:auto_lyrics_player/play_queue.dart';
import 'package:auto_lyrics_player/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

List<Song> songs(int n) => [
  for (var i = 0; i < n; i++) Song('/m/$i.mp3', title: '$i'),
];

/// The titles heard, starting from the first and pressing "next".
List<String> heard(PlayQueue queue, List<Song> list, int presses) {
  queue
    ..songs = list
    ..choose(list.first);
  return [
    list.first.title,
    for (var i = 0; i < presses; i++) queue.next()!.title,
  ];
}

void main() {
  test('shuffled, at least ten songs come between repeats', () {
    for (var seed = 0; seed < 40; seed++) {
      for (final size in [11, 12, 25]) {
        final queue = PlayQueue(random: Random(seed))
          ..shuffle = true
          ..repeat = Repeat.all;
        final order = heard(queue, songs(size), size * 6);
        final last = <String, int>{};
        for (final (at, title) in order.indexed) {
          if (last[title] case final int before) {
            expect(at - before, greaterThan(10), reason: 'seed $seed, $size');
          }
          last[title] = at;
        }
      }
    }
  });

  test('a short list plays every song before repeating one', () {
    final queue = PlayQueue(random: Random(1))
      ..shuffle = true
      ..repeat = Repeat.all;
    final order = heard(queue, songs(4), 11);
    for (var i = 0; i + 4 <= order.length; i++) {
      expect(order.sublist(i, i + 4).toSet().length, 4);
    }
  });

  test('shuffled without repeat, it stops after every song once', () {
    final queue = PlayQueue(random: Random(3))..shuffle = true;
    final order = heard(queue, songs(20), 19);
    expect(order.toSet().length, 20);
    expect(queue.hasNext, isFalse);
    expect(queue.next(), isNull);
  });

  test('going back retraces what was heard, then continues', () {
    final queue = PlayQueue(random: Random(7))..shuffle = true;
    final order = heard(queue, songs(20), 3);
    expect(queue.previous()!.title, order[2]);
    expect(queue.previous()!.title, order[1]);
    expect(queue.next()!.title, order[2]);
    expect(queue.next()!.title, order[3]);
  });

  test('in list order, repeat all goes round and off stops', () {
    final list = songs(3);
    final queue = PlayQueue()..songs = list;
    queue.choose(list.last);
    expect(queue.next(), isNull);
    queue.repeat = Repeat.all;
    expect(queue.next()!.title, '0');
    expect(queue.previous()!.title, '2');
  });

  test('a finished song is restarted only when repeating one', () async {
    final engine = SilentEngine();
    final app = AppController(engine: engine, lyrics: MemoryLyrics());
    await app.addSongs(songs(3));
    app.cycleRepeat();
    app.cycleRepeat();
    expect(app.repeat, Repeat.one);
    await app.finished();
    expect((engine.restarted, app.current!.title), (1, '0'));
    // The button still moves on.
    await app.next();
    expect(app.current!.title, '1');
    app.cycleRepeat();
    await app.finished();
    expect((engine.restarted, app.current!.title), (1, '2'));
  });

  test('pressing play with nothing loaded starts the library', () async {
    final app = AppController(
      engine: SilentEngine(),
      lyrics: MemoryLyrics(),
      settings: Settings()..shuffle = true,
      random: Random(5),
      collection: Collection(songs: songs(30)),
    );
    await app.playOrPause();
    expect(app.current, isNotNull);
    expect(app.current!.title, isNot('0'));
  });
}
