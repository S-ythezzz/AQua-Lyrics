/// Search results, with the repeats folded together and the likeliest first.
library;

import 'consensus.dart';
import 'lyrics.dart';
import 'romaji.dart';

/// One search result the user may pick.
class LyricsChoice {
  LyricsChoice({
    required this.title,
    required this.artist,
    required this.source,
    required this.fetch,
    this.duration,
    this.preview,
    this.copies = 1,
  });

  final String title;
  final String artist;
  final String source;
  final Duration? duration;
  final Future<List<LyricLine>> Function() fetch;

  /// The lines, when the search already returned them.
  final List<LyricLine>? preview;

  /// How many uploads this result stands for.
  final int copies;
}

/// What the lines are written in, or null before they are known.
String? scriptOf(List<LyricLine>? lines) {
  if (lines == null) return null;
  final text = lines.map((l) => l.text).join();
  if (RegExp(r'[ぁ-ヿ]').hasMatch(text)) return 'Japanese';
  if (RegExp(r'[가-힣]').hasMatch(text)) return 'Korean';
  if (RegExp(r'[㐀-鿿]').hasMatch(text)) return 'Chinese';
  return 'Latin letters';
}

final _noVocals = RegExp(
  r'カラオケ|karaoke|instrumental|off[\s-]?vocal|伴奏|\(inst\.?\)',
  caseSensitive: false,
);

/// A title without the "(Cover)" or "[Official]" some uploads add.
String _bare(String title) {
  final bare = letters(
    title.replaceAll(RegExp(r'[(\[（【][^)\]）】]*[)\]）】]'), ''),
  );
  return bare.isEmpty ? letters(title) : bare;
}

int lengthGap(LyricsChoice c, Duration? length) =>
    length == null || c.duration == null
    ? 9999
    : (c.duration! - length).inSeconds.abs();

bool _sameUpload(LyricsChoice a, LyricsChoice b) {
  if (_bare(a.title) != _bare(b.title)) return false;
  if (!alike(a.artist, b.artist)) return false;
  if (a.duration != null &&
      b.duration != null &&
      (a.duration! - b.duration!).inSeconds.abs() > 3) {
    return false;
  }
  final x = scriptOf(a.preview), y = scriptOf(b.preview);
  if (x != null && y != null) return x == y;
  // An unseen result may be in the original writing: never hide it behind a
  // romanised one.
  return x != 'Latin letters' && y != 'Latin letters';
}

LyricsChoice _fold(List<LyricsChoice> group) {
  final timed = [
    for (final c in group)
      if (c.preview != null && isSynced(c.preview!)) c,
  ];
  final known = [
    for (final c in group)
      if (c.preview != null) c,
  ];
  final first = timed.isNotEmpty
      ? timed.first
      : (known.isNotEmpty ? known.first : group.first);
  final lines = timed.length > 1
      ? consensus([for (final c in timed) c.preview!])
      : first.preview;
  return LyricsChoice(
    title: first.title,
    artist: first.artist,
    source: {for (final c in group) c.source}.join(' + '),
    duration: first.duration,
    preview: lines,
    copies: group.length,
    fetch: lines == null ? first.fetch : () async => lines,
  );
}

List<String> _queryWords(String query) => [
  for (final w in query.split(RegExp(r'\s+')))
    if (letters(w).length > 1) letters(w),
];

int _hits(LyricsChoice c, List<String> words) =>
    words.where(letters('${c.title} ${c.artist}').contains).length;

/// Whether this is probably the song: the right length, and either named as
/// asked or written in a script the words asked for cannot match.
bool likely(LyricsChoice c, {required String query, Duration? length}) {
  final named = _hits(c, _queryWords(query)) > 0;
  if (length == null) return named;
  return lengthGap(c, length) <= 3 &&
      (named ||
          hasForeignScript(
            '${c.title} ${c.artist} ${c.preview?.map((l) => l.text).join()}',
          ));
}

/// Folds repeated uploads into one, drops karaoke versions, and sorts by how
/// likely each is to be the song of this [length] the [query] asks for.
List<LyricsChoice> tidy(
  List<LyricsChoice> found, {
  required String query,
  Duration? length,
}) {
  final groups = <List<LyricsChoice>>[];
  for (final choice in found) {
    if (_noVocals.hasMatch('${choice.title} ${choice.artist}')) continue;
    final group = groups.where((g) => _sameUpload(g.first, choice));
    if (group.isEmpty) {
      groups.add([choice]);
    } else {
      group.first.add(choice);
    }
  }

  final words = _queryWords(query);
  int score(LyricsChoice c) {
    var points = _hits(c, words) * 100;
    if (lengthGap(c, length) <= 3) points += 1000;
    if (c.preview != null && isSynced(c.preview!)) points += 40;
    if (scriptOf(c.preview) case final s? when s != 'Latin letters') {
      points += 30;
    }
    return points + (c.copies > 9 ? 9 : c.copies);
  }

  final folded = [for (final g in groups) _fold(g)];
  return folded..sort((a, b) => score(b).compareTo(score(a)));
}
