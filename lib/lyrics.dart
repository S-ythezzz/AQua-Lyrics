/// One lyric line. [ms] is null until the line has been synced.
class LyricLine {
  LyricLine(this.text, {this.ms, this.roman});

  String text;
  int? ms;

  /// Pronunciation typed by the user. Overrides the automatic one.
  String? roman;

  Map<String, dynamic> toJson() => {'text': text, 'ms': ms, 'roman': roman};

  factory LyricLine.fromJson(Map<String, dynamic> j) => LyricLine(
    j['text'] as String,
    ms: j['ms'] as int?,
    roman: j['roman'] as String?,
  );
}

final _stamp = RegExp(r'\[(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final _tag = RegExp(r'^\[[a-z]+:.*\]$', caseSensitive: false);
final _offset = RegExp(r'^\[offset:\s*([+-]?\d+)\]$', caseSensitive: false);

/// Reads LRC or plain text. Words are kept exactly as written.
List<LyricLine> parseLyrics(String source) {
  final synced = <LyricLine>[];
  final plain = <LyricLine>[];
  var offset = 0;

  for (final raw in source.split('\n')) {
    final line = raw.trim();
    final shift = _offset.firstMatch(line);
    if (shift != null) {
      offset = int.parse(shift.group(1)!);
      continue;
    }
    if (_tag.hasMatch(line)) continue;

    // Timestamps sit at the start of the line; one line may carry several.
    var rest = line;
    final times = <int>[];
    Match? m;
    while ((m = _stamp.matchAsPrefix(rest)) != null) {
      final fraction = (m!.group(3) ?? '').padRight(3, '0');
      times.add(
        int.parse(m.group(1)!) * 60000 +
            int.parse(m.group(2)!) * 1000 +
            int.parse(fraction),
      );
      rest = rest.substring(m.end).trimLeft();
    }

    if (times.isEmpty) {
      if (rest.isNotEmpty) plain.add(LyricLine(rest));
    } else {
      for (final t in times) {
        synced.add(LyricLine(rest, ms: t));
      }
    }
  }

  if (synced.isEmpty) return plain;
  for (final l in synced) {
    // A positive LRC offset makes lyrics appear sooner.
    final t = l.ms! - offset;
    l.ms = t < 0 ? 0 : t;
  }
  synced.sort((a, b) => a.ms!.compareTo(b.ms!));
  return synced;
}

/// Moves every timed line so the first sung one starts at [ms]. For audio with
/// an intro the timing was not made for, such as a music video.
List<LyricLine> startingAt(List<LyricLine> lines, int ms) {
  final first = lines.where((l) => l.ms != null && l.text.trim().isNotEmpty);
  return first.isEmpty ? lines : shifted(lines, ms - first.first.ms!);
}

/// Moves every timed line [by] milliseconds; positive shows them later.
List<LyricLine> shifted(List<LyricLine> lines, int by) => [
  for (final l in lines)
    LyricLine(
      l.text,
      ms: l.ms == null ? null : (l.ms! + by < 0 ? 0 : l.ms! + by),
      roman: l.roman,
    ),
];

/// A time as the editor shows it, like 1:05.50.
String formatTime(int? ms) {
  if (ms == null) return '';
  final seconds = (ms ~/ 1000 % 60).toString().padLeft(2, '0');
  final hundredths = (ms % 1000 ~/ 10).toString().padLeft(2, '0');
  return '${ms ~/ 60000}:$seconds.$hundredths';
}

/// Null for blank or unreadable input.
int? parseTime(String text) {
  final parsed = parseLyrics('[${text.trim()}]x');
  return parsed.isEmpty ? null : parsed.first.ms;
}

/// Line [index] alone starts at [ms].
List<LyricLine> retimed(List<LyricLine> lines, int index, int ms) => [
  for (var i = 0; i < lines.length; i++)
    i == index
        ? LyricLine(lines[i].text, ms: ms, roman: lines[i].roman)
        : lines[i],
];

/// Line [index] starts at [ms], and those after it move with it.
List<LyricLine> shiftedFrom(List<LyricLine> lines, int index, int ms) {
  final old = lines[index].ms;
  if (old == null) return retimed(lines, index, ms);
  return [...lines.take(index), ...shifted(lines.sublist(index), ms - old)];
}

bool isSynced(List<LyricLine> lines) =>
    lines.isNotEmpty && lines.any((l) => l.ms != null);

/// Index of the line being sung at [positionMs], or -1 before the first one.
int activeLine(List<LyricLine> lines, int positionMs) {
  var active = -1;
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].ms;
    if (t != null && t <= positionMs) active = i;
  }
  return active;
}
