import 'package:material_ui/material_ui.dart';

import 'lyrics.dart';
import 'ui.dart';

/// Asks for a line's words, pronunciation and time. Null when cancelled or
/// left without words.
Future<LyricLine?> askLine(
  BuildContext context,
  LyricLine line, {
  String title = 'Edit line',
}) async {
  final values = await askFields(
    context,
    title: title,
    fields: [
      (label: 'Lyrics', value: line.text),
      (label: 'Pronunciation (blank = automatic)', value: line.roman ?? ''),
      (label: 'Time, like 1:05.50 (blank = none)', value: formatTime(line.ms)),
    ],
  );
  if (values == null || values[0].trim().isEmpty) return null;
  final roman = values[1].trim();
  return LyricLine(
    values[0].trim(),
    roman: roman.isEmpty ? null : roman,
    // An untouched time keeps its full precision.
    ms: values[2] == formatTime(line.ms) ? line.ms : parseTime(values[2]),
  );
}
