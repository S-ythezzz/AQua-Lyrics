import 'package:auto_lyrics_player/lyrics.dart';
import 'package:auto_lyrics_player/romanize.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses timestamps, repeats and offset', () {
    final lines = parseLyrics(
      '[ti:x]\n[offset:500]\n[00:10.50][00:30.5]one\n[00:20]two',
    );
    expect(lines.map((l) => l.ms), [10000, 19500, 30000]);
    expect(lines.map((l) => l.text), ['one', 'two', 'one']);
  });

  test('keeps plain lyrics unsynced', () {
    final lines = parseLyrics('one\r\n\r\ntwo');
    expect(lines.map((l) => l.text), ['one', 'two']);
    expect(isSynced(lines), isFalse);
  });

  test('finds the active line', () {
    final lines = parseLyrics('[00:01]a\n[00:05]b');
    expect(activeLine(lines, 0), -1);
    expect(activeLine(lines, 4999), 0);
    expect(activeLine(lines, 5000), 1);
  });

  test('romanizes kana and Hangul', () {
    expect(romanize('ありがとう'), 'arigatou');
    expect(romanize('きって'), 'kitte');
    expect(romanize('コーヒー'), 'koohii');
    expect(romanize('しゃしん'), 'shashin');
    expect(romanize('사랑해'), 'saranghae');
    expect(romanize('음악'), 'eumak');
  });

  test('does not guess kanji or romanize Latin text', () {
    expect(romanize('音楽'), isNull);
    expect(romanize('hello'), isNull);
  });

  test('reads kanji lines only in a song that has kana', () {
    // Stands in for the Rust dictionary, which has its own tests.
    List<String> words(String line) => ['オンガク', 'ヲ', 'キク'];
    expect(romanizeLines(['音楽を聴く'], words), ['ongaku o kiku']);
    expect(romanizeLines(['音楽', 'を'], words).first, 'ongaku o kiku');
    expect(romanizeLines(['音楽'], words), [null]);
    expect(romanizeLines(['사랑해', 'を'], words).first, 'saranghae');
  });

  test('shows nothing when a kanji has no reading', () {
    expect(romanizeLines(['を龘'], (_) => ['ヲ', '龘']), [null]);
  });
}
