/// Romaji that people wrote for a song, used in place of the dictionary's
/// guess. A dictionary cannot know how a word is sung (二人 is usually
/// "futari", not "ninin"; 歪 may be "hizu" or "yuga"); someone who typed the
/// song out does.
library;

import 'dart:math';

/// One person's romaji for a song: (original line, romaji). The original is
/// empty when they wrote only the romaji.
typedef Sheet = List<(String, String)>;

final _foreign = RegExp(r'[぀-ヿ㐀-鿿가-힣]');

/// Whether the text is written in Japanese, Chinese or Korean characters.
bool hasForeignScript(String text) => _foreign.hasMatch(text);

/// Only letters and digits, in any script, for comparing names and lines.
String letters(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Whether one name holds the other, as "miwa (ミワ)" holds "miwa".
bool alike(String a, String b) {
  final x = letters(a), y = letters(b);
  return x.isNotEmpty && y.isNotEmpty && (x.contains(y) || y.contains(x));
}

/// "Shōganai" as plainly typed, "Shoganai". Some searches need it.
String plainAccents(String text) {
  const plain = {
    'ā': 'a', 'ī': 'i', 'ū': 'u', 'ē': 'e', 'ō': 'o', //
    'Ā': 'A', 'Ī': 'I', 'Ū': 'U', 'Ē': 'E', 'Ō': 'O',
  };
  var s = text;
  plain.forEach((from, to) => s = s.replaceAll(from, to));
  return s;
}

/// Reduces spelling differences in romaji, so only the sounds are compared.
String sounds(String text) {
  var s = text.toLowerCase();
  const long = {'ā': 'a', 'ī': 'ii', 'ū': 'u', 'ē': 'ee', 'ō': 'o'};
  long.forEach((from, to) => s = s.replaceAll(from, to));
  return s
      .replaceAll(RegExp('[^a-z]'), '')
      .replaceAll('wo', 'o')
      .replaceAll('ou', 'o')
      .replaceAll('oo', 'o')
      .replaceAll('uu', 'u');
}

/// Edit distances between every start of [a] and every start of [b].
List<List<int>> _distances(String a, String b) {
  final d = [
    for (var i = 0; i <= a.length; i++)
      List<int>.generate(b.length + 1, (j) => i == 0 ? j : (j == 0 ? i : 0)),
  ];
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      d[i][j] = min(
        min(d[i][j - 1], d[i - 1][j]) + 1,
        d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
      );
    }
  }
  return d;
}

/// 1 for the same sounds, 0 for nothing in common.
double _likeness(String a, String b) {
  final longest = max(a.length, b.length);
  return longest == 0 ? 0 : 1 - _distances(a, b)[a.length][b.length] / longest;
}

/// Where a reading was found in a sheet: lines [from] to [to].
typedef _Match = ({String text, double score, int from, int to});

/// One written line, or two joined: the writer may have split a line.
_Match _span(String sounds, List<(String, String)> sheet, int from, int to) {
  final lines = sheet.sublist(from, to + 1);
  return (
    text: lines.map((l) => l.$1).join(' '),
    score: _likeness(sounds, lines.map((l) => l.$2).join()),
    from: from,
    to: to,
  );
}

/// Pairs the song's lines with the sheet's, both read in order. Order is good
/// evidence, so a line may differ a lot (the wrong word can be most of it) and
/// still be recognised.
List<_Match?> _align(List<String> song, List<(String, String)> sheet) {
  const enough = 0.4;
  final total = [
    for (var i = 0; i <= song.length; i++)
      List<double>.filled(sheet.length + 1, 0),
  ];
  final used = [
    for (var i = 0; i <= song.length; i++)
      List<_Match?>.filled(sheet.length + 1, null),
  ];
  for (var i = 1; i <= song.length; i++) {
    for (var j = 1; j <= sheet.length; j++) {
      total[i][j] = max(total[i - 1][j], total[i][j - 1]);
      if (song[i - 1].isEmpty) continue;
      for (var from = j - 1; from >= 0 && from >= j - 2; from--) {
        final match = _span(song[i - 1], sheet, from, j - 1);
        final sum = total[i - 1][from] + match.score - 0.35;
        if (match.score > enough && sum > total[i][j]) {
          total[i][j] = sum;
          used[i][j] = match;
        }
      }
    }
  }

  final found = List<_Match?>.filled(song.length, null);
  for (var i = song.length, j = sheet.length; i > 0 && j > 0;) {
    final match = used[i][j];
    if (match != null) {
      found[i - 1] = match;
      i--;
      j = match.from;
    } else if (total[i][j] == total[i - 1][j]) {
      i--;
    } else {
      j--;
    }
  }
  return found;
}

/// The written line for each line of the song, judged by sound alone.
List<_Match?> _bySound(List<String> song, List<(String, String)> sheet) {
  final found = _align(song, sheet);
  final result = [...found];
  for (var i = 0; i < song.length; i++) {
    if (found[i] != null) continue;
    final before = i > 0 ? found[i - 1] : null;
    final after = i + 1 < song.length ? found[i + 1] : null;
    if (before != null && after != null && after.from == before.to + 2) {
      // Exactly one written line sits between two recognised neighbours.
      result[i] = _span(song[i], sheet, before.to + 1, before.to + 1);
      continue;
    }
    // Out of order, such as a chorus written only once: demand a close match.
    if (song[i].isEmpty) continue;
    var best = song[i].length < 8 ? 0.75 : 0.7;
    for (var j = 0; j < sheet.length; j++) {
      final match = _span(song[i], sheet, j, j);
      if (match.score > best) {
        best = match.score;
        result[i] = match;
      }
    }
  }
  return result;
}

/// A line written with the same original words is certain. The rest are
/// matched by sound.
List<_Match?> _lookUp(List<String> lines, List<String> song, Sheet sheet) {
  final usable = [
    for (final (original, roman) in sheet)
      if (!hasForeignScript(roman) && sounds(roman).isNotEmpty)
        (original, roman.trim()),
  ];
  final exact = {
    for (final (original, roman) in usable)
      if (letters(original).isNotEmpty) letters(original): roman,
  };
  final found = _bySound(song, [
    for (final (_, roman) in usable) (roman, sounds(roman)),
  ]);
  return [
    for (var i = 0; i < lines.length; i++)
      if (exact[letters(lines[i])] case final String text)
        (text: text, score: 1.0, from: 0, to: 0)
      else if (found[i] case final _Match m
          when _similarLength(song[i], sounds(m.text)))
        m
      else
        null,
  ];
}

/// A match by sound that is much longer or shorter than the dictionary's
/// reading comes from lines split somewhere else.
bool _similarLength(String guess, String written) =>
    guess.isEmpty ||
    guess.length <= written.length * 1.4 &&
        written.length <= guess.length * 1.4;

/// A program that writes romaji sometimes spells the particle は as written,
/// "ha"; people do not. Its kanji readings are wrong often enough that none of
/// it is used.
bool _transliterated(
  List<String> lines,
  List<String?> automatic,
  List<_Match?> matches,
) {
  var wa = 0, ha = 0;
  for (var i = 0; i < lines.length; i++) {
    final match = matches[i], guess = automatic[i];
    if (match == null || guess == null || !lines[i].contains('は')) continue;
    final words = _words(guess);
    if (!words.contains('wa')) continue;
    final parts = _cut(match.text, words);
    for (var w = 0; w < words.length; w++) {
      if (words[w] != 'wa') continue;
      final said = parts[w].toLowerCase();
      if (said == 'wa') wa++;
      if (said == 'ha') ha++;
    }
  }
  // One slip among more than ten particles is a typo, not a program.
  return ha > 0 && ha * 10 >= wa;
}

/// Cuts [written] where the words of the dictionary's reading begin and end.
List<String> _cut(String written, List<String> words) {
  final places = [
    for (var i = 0; i < written.length; i++)
      if (letters(written[i]).isNotEmpty) i,
  ];
  final a = words.join().toLowerCase();
  final b = [for (final i in places) written[i].toLowerCase()].join();
  final at = _positions(a, b);
  final parts = <String>[];
  var length = 0, start = 0;
  for (var w = 0; w < words.length; w++) {
    length += words[w].length;
    final end = w == words.length - 1 ? b.length : max(start, at[length]);
    parts.add(
      start < end
          ? written.substring(places[start], places[end - 1] + 1).trim()
          : '',
    );
    start = end;
  }
  return parts;
}

/// A small ゃ typed as a full や, "giyakuten" for "gyakuten".
bool _slip(String written, String guess) =>
    sounds(written) != sounds(guess) &&
    sounds(written).replaceAllMapped(
          RegExp('([kgnhbpmr])iy(?=[auo])'),
          (m) => '${m[1]}y',
        ) ==
        sounds(guess);

/// Keeps the written reading, except for words the original already settles
/// ([fixed], one entry per word of [guess]) and words the writer left out.
String _merge(String written, String guess, List<bool> fixed) {
  final words = _words(guess);
  if (words.length != fixed.length) return written;
  final parts = _cut(written, words);
  var changed = false;
  for (var w = 0; w < words.length; w++) {
    if (parts[w].isEmpty ||
        fixed[w] && sounds(parts[w]) != sounds(words[w]) ||
        _slip(parts[w], words[w])) {
      parts[w] = words[w];
      changed = true;
    }
  }
  return changed ? parts.join(' ') : written;
}

final _japanese = RegExp(r'[぀-ヿ㐀-鿿]');

/// Replaces each of the [automatic] readings of [lines] with a written one
/// where the line is recognised. With several [sheets], the most common
/// spelling wins. [fixed] says which words of a Japanese line the writing
/// already settles; those keep the dictionary's reading.
List<String?> preferWritten(
  List<String> lines,
  List<String?> automatic,
  List<Sheet> sheets, {
  List<bool> Function(String line)? fixed,
}) {
  final song = [for (final guess in automatic) sounds(guess ?? '')];
  final matches = [
    for (final sheet in sheets) _lookUp(lines, song, sheet),
  ].where((m) => !_transliterated(lines, automatic, m)).toList();

  String? read(int i) {
    final guess = automatic[i];
    final text = _vote(song[i], guess, [for (final m in matches) ?m[i]]);
    if (fixed == null ||
        text == null ||
        guess == null ||
        text == guess ||
        !_japanese.hasMatch(lines[i])) {
      return text;
    }
    return _merge(text, guess, fixed(lines[i]));
  }

  return [
    for (var i = 0; i < lines.length; i++)
      // A blank or English line needs no romaji.
      if (hasForeignScript(lines[i])) read(i) else automatic[i],
  ];
}

String? _vote(String guessed, String? guess, List<_Match> matches) {
  final votes = <String, List<_Match>>{};
  for (final match in matches) {
    (votes[sounds(match.text)] ??= []).add(match);
  }
  if (votes.isEmpty) return guess;

  // On a tie, what a person changed in a clearly matching line counts for
  // more than what agrees with the dictionary.
  double rank(MapEntry<String, List<_Match>> v) {
    final like = _likeness(guessed, v.key);
    final merit = like >= 0.6
        ? 2 - like
        : v.value.map((m) => m.score).reduce(max);
    return v.value.length * 10 + merit;
  }

  final winner = votes.entries.reduce((a, b) => rank(b) > rank(a) ? b : a);
  // Prefer a copy written in words over one written in syllables.
  final text = winner.value
      .map((m) => m.text)
      .reduce((a, b) => _wordLength(b) > _wordLength(a) ? b : a);
  return guess == null || _wordLength(text) > 2.8 ? text : respace(text, guess);
}

List<String> _words(String text) =>
    text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

double _wordLength(String text) {
  final words = _words(text);
  return words.length < 3 ? 99 : words.join().length / words.length;
}

/// For each position in [a], the matching position in [b].
List<int> _positions(String a, String b) {
  final d = _distances(a, b);
  final at = List<int>.filled(a.length + 1, 0);
  for (var i = a.length, j = b.length; i > 0;) {
    at[i] = j;
    if (j > 0 && d[i][j] == d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)) {
      i--;
      j--;
    } else if (d[i][j] == d[i - 1][j] + 1) {
      i--;
    } else {
      j--;
    }
  }
  return at;
}

/// Joins romaji written syllable by syllable ("hi zu ma se te yo") into words,
/// breaking where the dictionary's reading does ("igamasete yo").
String respace(String written, String guess) {
  final parts = _words(written);
  final words = _words(guess);
  if (parts.isEmpty || words.isEmpty) return written;
  final a = words.join().toLowerCase();
  final b = parts.join().toLowerCase();
  final at = _positions(a, b);

  final ends = <int>[];
  for (final part in parts) {
    ends.add((ends.isEmpty ? 0 : ends.last) + part.length);
  }
  final breaks = <int>{};
  var length = 0;
  for (final word in words.take(words.length - 1)) {
    length += word.length;
    final target = at[length];
    breaks.add(
      ends.reduce((x, y) => (y - target).abs() < (x - target).abs() ? y : x),
    );
  }

  final out = StringBuffer();
  for (var i = 0; i < parts.length; i++) {
    out.write(parts[i]);
    if (i + 1 < parts.length && breaks.contains(ends[i])) out.write(' ');
  }
  return out.toString();
}
