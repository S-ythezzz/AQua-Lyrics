import 'package:auto_lyrics_player/consensus.dart';
import 'package:auto_lyrics_player/lyrics.dart';
import 'package:flutter_test/flutter_test.dart';

List<LyricLine> upload(List<int> times, [List<String>? words]) => [
  for (var i = 0; i < times.length; i++)
    LyricLine((words ?? ['one', 'two', 'three'])[i], ms: times[i]),
];

void main() {
  test('an early first upload is outvoted', () {
    final result = consensus([
      upload([200, 4200, 8200]),
      upload([1000, 5000, 9000]),
      upload([1100, 5100, 9100]),
      upload([900, 4900, 8900]),
    ]);
    expect(result.map((l) => l.ms), [950, 4950, 8950]);
  });

  test('one line that is off takes the middle time', () {
    final result = consensus([
      upload([1000, 7500, 9000]),
      upload([1000, 5000, 9100]),
      upload([1000, 5100, 8900]),
    ]);
    expect(result[1].ms, 5100);
  });

  test('copies count once and the original writing is kept', () {
    final copy = upload([100, 4100, 8100]);
    final result = consensus([
      copy,
      upload([100, 4100, 8100]),
      upload([1000, 5000, 9000], ['一', '二', '三']),
    ]);
    expect(result.first.text, '一');
    expect(consensus([]), isEmpty);
  });
}
