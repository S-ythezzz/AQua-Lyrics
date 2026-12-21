import 'package:auto_lyrics_player/lrclib.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> match(int duration, {String? synced, String? plain}) => {
  'duration': duration,
  'syncedLyrics': synced,
  'plainLyrics': plain,
};

void main() {
  test('reads title and artist out of video file names', () {
    for (final (title, artist) in [
      ('Band 『Song』Music Video', ''),
      ('Band「Song」MV', ''),
      ('Band - Song (Official Video)', ''),
      ('Song [Official Audio]', 'Band'),
      ('Song', 'Band'),
    ]) {
      expect(searchNames(title, artist), (title: 'Song', artist: 'Band'));
    }
    expect(searchNames('Video Games', 'Band').title, 'Video Games');
  });

  test('takes timing only from a version of the same length', () {
    const length = Duration(seconds: 267);
    final other = match(249, synced: 'timed 249', plain: 'words 249');
    final closer = match(250, plain: 'words 250');
    final same = match(268, synced: 'timed 268', plain: 'words 268');

    expect(pickLyrics([other, closer, same], length)!.timed, ['timed 268']);
    final words = pickLyrics([other, closer], length)!;
    expect(words.timed, isEmpty);
    expect(words.plain, 'words 250');
    expect(pickLyrics([other], length, wordsFromOtherLengths: false), isNull);
  });

  test('a free-text result must be the same song', () {
    final m = {'trackName': 'chAngE', 'artistName': 'miwa (ミワ)'};
    expect(sameSong(m, 'Change', 'miwa'), isTrue);
    expect(sameSong(m, 'Change', 'Other'), isFalse);
    expect(sameSong(m, 'Exchange', 'miwa'), isFalse);
  });
}
