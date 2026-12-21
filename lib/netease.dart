/// NetEase Cloud Music, a second source of lyrics. It has many Japanese and
/// Korean songs, often with romaji for each line. These web addresses are
/// public but undocumented, so they may change without notice.
library;

import 'lyrics.dart';
import 'romaji.dart';
import 'web.dart';

class NeteaseSong {
  NeteaseSong(this.id, this.title, this.artist, this.duration);

  final int id;
  final String title;
  final String artist;
  final Duration duration;
}

class NeteaseLyrics {
  NeteaseLyrics(this.lines, this.romaji);

  /// In the original script. Timed if the upload was.
  final List<LyricLine> lines;
  final Sheet romaji;
}

Future<List<NeteaseSong>> searchNetease(String query) async {
  final data = await getJson(
    Uri.https('music.163.com', '/api/search/get', {
      's': query,
      'type': '1',
      'limit': '30',
    }),
  );
  final result = data is Map ? data['result'] : null;
  final songs = result is Map ? result['songs'] : null;
  if (songs is! List) return [];
  return [
    for (final s in songs.whereType<Map>())
      NeteaseSong(
        s['id'] as int,
        '${s['name']}',
        [
          for (final a in (s['artists'] as List? ?? []).whereType<Map>())
            '${a['name']}',
        ].join(', '),
        Duration(milliseconds: s['duration'] as int? ?? 0),
      ),
  ];
}

Future<NeteaseLyrics> neteaseLyrics(int id) async {
  final data = await getJson(
    Uri.https('music.163.com', '/api/song/lyric', {
      'id': '$id',
      'lv': '1',
      'kv': '1',
      'tv': '-1',
      'rv': '-1',
    }),
  );
  String part(String key) => data is Map && data[key] is Map
      ? '${(data[key] as Map)['lyric'] ?? ''}'
      : '';
  return parseNetease(part('lrc'), part('romalrc'));
}

/// "Lyrics by", "composed by" and the like, listed among the lines.
final _credit = RegExp(
  r'^\s*(作词|作詞|作曲|编曲|編曲|制作|製作|混音|母带|和声|吉他|贝斯|鼓|录音|监制|監製|出品|词|詞|曲|OP|SP)'
  r'[^:：]{0,10}[:：]',
);

/// Pairs each line with its romaji, which carries the same timestamp.
NeteaseLyrics parseNetease(String lrc, String romaji) {
  var lines = [
    for (final l in parseLyrics(lrc))
      // The second is the notice for an instrumental.
      if (!_credit.hasMatch(l.text) && !l.text.contains('纯音乐')) l,
  ];
  if (lines.every((l) => l.text.isEmpty)) lines = [];
  final byTime = {
    for (final l in parseLyrics(romaji))
      if (l.ms != null) l.ms!: l.text,
  };
  return NeteaseLyrics(lines, [
    for (final l in lines)
      if (byTime[l.ms] case final String roman when roman.isNotEmpty)
        (l.text, roman),
  ]);
}

/// The result that is surely this song, preferring one of the same length.
NeteaseSong? pickNetease(
  List<NeteaseSong> results, {
  required String title,
  required String artist,
  required Duration? duration,
  required String? Function(String text) read,
}) {
  final sure = sureNetease(
    results,
    title: title,
    artist: artist,
    duration: duration,
    read: read,
  );
  return sure.isEmpty ? null : sure.first;
}

/// The results that are surely this song, those of the same length first.
/// Titles may be in another script than ours, so [read] spells one in romaji.
List<NeteaseSong> sureNetease(
  List<NeteaseSong> results, {
  required String title,
  required String artist,
  required Duration? duration,
  required String? Function(String text) read,
}) {
  int gap(NeteaseSong s) =>
      duration == null ? 0 : (s.duration - duration).inSeconds.abs();
  bool titled(NeteaseSong s) =>
      letters(s.title) == letters(title) ||
      sounds(title).isNotEmpty && sounds(read(s.title) ?? '') == sounds(title);

  final sure = [
    for (final s in results)
      if (titled(s) &&
          (alike(s.artist, artist) || duration != null && gap(s) <= 3))
        s,
  ]..sort((a, b) => gap(a).compareTo(gap(b)));
  return sure;
}
