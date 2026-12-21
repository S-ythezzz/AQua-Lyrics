/// Timed lyrics are typed in by volunteers, and uploads of one song often
/// disagree by a second or more. Rather than trust the first one found, take
/// the upload the others agree with, and the middle time for each line.
library;

import 'lyrics.dart';
import 'romaji.dart';

bool _original(List<LyricLine> upload) =>
    upload.any((l) => hasForeignScript(l.text));

double _middle(List<num> values) {
  final v = [...values]..sort();
  final half = v.length ~/ 2;
  return v.length.isOdd ? v[half].toDouble() : (v[half - 1] + v[half]) / 2;
}

/// The time [upload] gives these words, nearest to [ms]. Null if it has them
/// nowhere close.
int? _timeIn(List<LyricLine> upload, String words, int ms) {
  int? best;
  for (final l in upload) {
    final t = l.ms;
    if (t == null || (t - ms).abs() > 6000 || letters(l.text) != words) {
      continue;
    }
    if (best == null || (t - ms).abs() < (best - ms).abs()) best = t;
  }
  return best;
}

/// The best timed lyrics that several uploads of one song support.
List<LyricLine> consensus(List<List<LyricLine>> uploads) {
  var pool = [
    for (final u in uploads)
      if (isSynced(u)) u,
  ];
  // The original writing comes before romanised copies.
  if (pool.any(_original)) pool = pool.where(_original).toList();
  // Copies of one upload are one opinion, not several.
  final seen = <String>{};
  pool = [
    for (final u in pool)
      if (seen.add(u.map((l) => '${l.ms} ${letters(l.text)}').join('|'))) u,
  ];
  if (pool.isEmpty) return [];
  if (pool.length == 1) return pool.first;

  List<LyricLine> sung(List<LyricLine> u) => [
    for (final l in u)
      if (l.ms != null && letters(l.text).isNotEmpty) l,
  ];
  // For each line of an upload, its time and those the others give.
  List<List<int>> opinions(List<LyricLine> upload) => [
    for (final l in upload)
      [
        ?l.ms,
        if (l.ms != null && letters(l.text).isNotEmpty)
          for (final other in pool)
            if (!identical(other, upload))
              ?_timeIn(other, letters(l.text), l.ms!),
      ],
  ];

  /// Higher when the words match the others and the times sit in the middle.
  double merit(List<LyricLine> upload) {
    final mine = sung(upload);
    if (mine.isEmpty) return -10;
    var words = 0.0;
    for (final other in pool) {
      if (identical(other, upload)) continue;
      final theirs = sung(other);
      final shared = mine
          .where((l) => _timeIn(other, letters(l.text), l.ms!) != null)
          .length;
      words += 2 * shared / (mine.length + theirs.length);
    }
    words /= pool.length - 1;
    final errors = [
      for (final times in opinions(mine))
        if (times.length > 1) (times.first - _middle(times)).abs(),
    ];
    final error = errors.isEmpty ? 3000.0 : _middle(errors);
    return words - 0.2 * (error > 3000 ? 3000 : error) / 1000;
  }

  final merits = [for (final u in pool) merit(u)];
  var best = 0;
  for (var i = 1; i < pool.length; i++) {
    if (merits[i] > merits[best]) best = i;
  }

  final chosen = pool[best];
  final times = opinions(chosen);
  var last = 0;
  return [
    for (var i = 0; i < chosen.length; i++)
      () {
        final line = chosen[i];
        final own = line.ms;
        if (own == null) return line;
        // Two opinions cannot say which of them is wrong.
        var ms = times[i].length >= 3 ? _middle(times[i]).round() : own;
        if (ms < last) ms = own < last ? last : own;
        last = ms;
        return LyricLine(line.text, ms: ms, roman: line.roman);
      }(),
  ];
}
