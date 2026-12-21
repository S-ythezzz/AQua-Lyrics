import 'package:auto_lyrics_player/collection.dart';
import 'package:auto_lyrics_player/controller.dart';
import 'package:auto_lyrics_player/lyrics.dart';
import 'package:auto_lyrics_player/netease.dart';
import 'package:auto_lyrics_player/romaji.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Sheet romanOnly(List<String> lines) => [for (final l in lines) ('', l)];

void main() {
  test('uses written romaji only for the line it clearly matches', () {
    final result = preferWritten(
      ['二人で', '空を見る', ''],
      ['ninin de arukou', 'sora o miru', null],
      [
        romanOnly(['Something else entirely', 'Futari de arukō']),
      ],
    );
    expect(result, ['Futari de arukō', 'sora o miru', null]);
  });

  test('the same original line is certain, and syllables become words', () {
    final result = preferWritten(['歪ませてよ'], ['igamasete yo'], [
      [('歪ませて よ', 'hi zu ma se te yo')],
    ]);
    expect(result, ['hizumasete yo']);
  });

  test('the most common spelling wins', () {
    final result = preferWritten(['二人で歩こう'], ['ninin de arukou'], [
      romanOnly(['ninin de arukou']),
      romanOnly(['futari de arukou']),
      romanOnly(['futari de arukou']),
    ]);
    expect(result, ['futari de arukou']);
  });

  test('a word written in kana is read as written', () {
    final result = preferWritten(
      ['君はここ'],
      ['kimi wa koko'],
      [
        [('君はここ', 'anata wa soko')],
      ],
      fixed: (_) => [false, true, true],
    );
    expect(result, ['anata wa koko']);
  });

  test('a word the upload leaves out is kept', () {
    final result = preferWritten(
      ['空を見るとか'],
      ['sora o miru toka'],
      [
        [('空を見るとか', 'sora wo miru')],
      ],
      fixed: (_) => [false, true, false, true],
    );
    expect(result, ['sora wo miru toka']);
  });

  test('an upload made by a program is not used', () {
    final result = preferWritten(
      ['君は強い'],
      ['kimi wa tsuyoi'],
      [
        [('君は強い', 'kimi ha shii')],
      ],
    );
    expect(result, ['kimi wa tsuyoi']);
  });

  test('a full ya typed for a small one is put right', () {
    final result = preferWritten(
      ['逆転の夜'],
      ['gyakuten no yoru'],
      [
        [('逆転の夜', 'giyakuten no yoru')],
      ],
      fixed: (_) => [false, true, false],
    );
    expect(result, ['gyakuten no yoru']);
  });

  test('written romaji is applied after the lyrics load', () async {
    final store = MemoryLyrics()
      ..written = [
        romanOnly(['futari de arukou']),
      ];
    store.saved['/a.mp3'] = [LyricLine('ににんであるこう', ms: 0)];
    final app = AppController(engine: SilentEngine(), lyrics: store);
    await app.addSongs([Song('/a.mp3', title: 'a')]);
    expect(app.pronunciations.single?.replaceAll(' ', ''), 'futaridearukou');
  });

  test('reads the second source, without its credit lines', () {
    final found = parseNetease(
      '[00:00.000] 作词 : someone\n[00:01.000]二人で\n[00:02.000]歩こう',
      '[00:01.000]fu ta ri de\n[00:02.000]a ru ko u',
    );
    expect(found.lines.map((l) => l.text), ['二人で', '歩こう']);
    expect(found.romaji, [('二人で', 'fu ta ri de'), ('歩こう', 'a ru ko u')]);
  });

  test('only a result that is surely the same song is taken', () {
    NeteaseSong result(String title, String artist, int seconds) =>
        NeteaseSong(seconds, title, artist, Duration(seconds: seconds));
    NeteaseSong? pick(List<NeteaseSong> results) => pickNetease(
      results,
      title: 'Yoru ni Kakeru',
      artist: 'Band',
      duration: const Duration(seconds: 260),
      read: (t) => t == '夜に駆ける' ? 'yoru ni kakeru' : null,
    );
    expect(pick([result('群青', 'Band', 260)]), isNull);
    expect(
      pick([result('夜に駆ける', 'Band', 200), result('夜に駆ける', 'バンド', 261)])!.id,
      261,
    );
  });

  test('leaves blank lines and differently split lines alone', () {
    final result = preferWritten(
      ['空を見る', '', '二人で'],
      ['sora o miru', null, 'futari de'],
      [
        romanOnly(['sora o miru futari', 'la la la', 'de']),
      ],
    );
    expect(result[1], isNull);
    expect(result[2], 'futari de');
  });

  test('an accented title matches the kana one', () {
    final found = pickNetease(
      [NeteaseSong(1, 'しょうがない', 'Band', const Duration(seconds: 199))],
      title: 'Shōganai',
      artist: 'Band',
      duration: const Duration(seconds: 199),
      read: (_) => 'shouga nai',
    );
    expect(found?.id, 1);
    expect(plainAccents('Shōganai'), 'Shoganai');
  });
}
