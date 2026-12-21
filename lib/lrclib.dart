import 'romaji.dart';
import 'web.dart';

class LrclibResult {
  LrclibResult({this.timed = const [], this.plain});

  /// Every timed upload of the right length.
  final List<String> timed;
  final String? plain;
}

final _videoNoise = RegExp(
  r'[(\[【（［][^)\]】）］]*(official|video|lyric|audio|\bmv\b|\bpv\b|\bhd\b|4k)'
  r'[^)\]】）］]*[)\]】）］]'
  r'|\b(official\s+)?(music\s+video|lyric\s+video|video|mv|pv)\s*$',
  caseSensitive: false,
);
final _quoted = RegExp(r'^(.*?)[「『](.+?)[」』]');
final _dashed = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$');

/// Cleans up names taken from a video's file name, such as
/// `Artist 『Title』Music Video` or `Artist - Title (Official Video)`.
({String title, String artist}) searchNames(String title, String artist) {
  var name = title.replaceAll(_videoNoise, '').trim();
  var by = artist.trim();
  final quoted = _quoted.firstMatch(name);
  if (quoted != null) {
    if (by.isEmpty) by = quoted.group(1)!.trim();
    name = quoted.group(2)!.trim();
  } else if (by.isEmpty) {
    final dashed = _dashed.firstMatch(name);
    if (dashed != null) {
      by = dashed.group(1)!.trim();
      name = dashed.group(2)!.trim();
    }
  }
  return (title: name.isEmpty ? title : name, artist: by);
}

/// Whether a free-text search result is really this song.
bool sameSong(Map<String, dynamic> match, String title, String artist) =>
    letters('${match['trackName']}') == letters(title) &&
    (artist.isEmpty || alike('${match['artistName']}', artist));

double _lengthGap(Map<String, dynamic> m, Duration? duration) =>
    duration == null
    ? 0
    : ((m['duration'] as num? ?? 0) - duration.inSeconds).abs().toDouble();

/// A different length usually means a different version, whose timing would
/// be wrong.
bool sameLength(Map<String, dynamic> m, Duration? duration) =>
    _lengthGap(m, duration) <= 3;

/// Takes the timed lyrics of the same length. Failing that, takes
/// only the words from the closest one.
LrclibResult? pickLyrics(
  List<Map<String, dynamic>> matches,
  Duration? duration, {
  bool wordsFromOtherLengths = true,
}) {
  // The original script comes before romanised copies of the same song.
  bool original(Map<String, dynamic> m) =>
      hasForeignScript('${m['plainLyrics'] ?? m['syncedLyrics'] ?? ''}');
  matches = [...matches.where(original), ...matches.where((m) => !original(m))];
  final fitting = matches.where((m) => sameLength(m, duration));
  final timed = [
    for (final m in fitting)
      if (m['syncedLyrics'] case final String text) text,
  ];
  if (timed.isNotEmpty) return LrclibResult(timed: timed);
  final worded = [
    for (final m in wordsFromOtherLengths ? matches : fitting)
      if (m['plainLyrics'] != null) m,
  ]..sort((a, b) => _lengthGap(a, duration).compareTo(_lengthGap(b, duration)));
  if (worded.isEmpty) return null;
  return LrclibResult(plain: worded.first['plainLyrics'] as String);
}

Future<List<Map<String, dynamic>>> searchLrclib(
  Map<String, String> query,
) async {
  final data = await getJson(Uri.https('lrclib.net', '/api/search', query));
  return data is List ? data.cast<Map<String, dynamic>>() : [];
}

/// Looks up a song on lrclib.net. Returns null if nothing matches, and throws
/// [Unreachable] when offline. Only the title and artist leave the device.
Future<LrclibResult?> fetchLyrics({
  required String title,
  required String artist,
  Duration? duration,
}) async {
  final names = searchNames(title, artist);
  if (names.title.isEmpty) return null;
  // Both searches return a limited list, and each holds uploads the other
  // lacks.
  final found = await Future.wait([
    if (names.artist.isNotEmpty)
      searchLrclib({'track_name': names.title, 'artist_name': names.artist}),
    searchLrclib({'q': '${names.artist} ${names.title}'.trim()}).then(
      (more) => [
        for (final m in more)
          if (sameSong(m, names.title, names.artist)) m,
      ],
    ),
  ]);
  final matches = [for (final list in found) ...list];
  // With no artist, another length may well be another song.
  return pickLyrics(
    matches,
    duration,
    wordsFromOtherLengths: names.artist.isNotEmpty,
  );
}

/// The romanised versions of a song that people have uploaded.
Future<List<Sheet>> fetchRomaji({
  required String title,
  required String artist,
}) async {
  final names = searchNames(title, artist);
  if (names.title.isEmpty || names.artist.isEmpty) return [];
  final matches = [
    ...await searchLrclib({
      'track_name': names.title,
      'artist_name': names.artist,
    }),
    ...(await searchLrclib({'q': '${names.artist} ${names.title}'}))
        .where((m) => sameSong(m, names.title, names.artist)),
  ];
  // Both searches may return the same upload.
  final uploads = <String>{
    for (final m in matches)
      if (m['plainLyrics'] case final String words
          when !hasForeignScript(words))
        words,
  };
  return [
    for (final words in uploads)
      [for (final line in words.split('\n')) ('', line)],
  ];
}
