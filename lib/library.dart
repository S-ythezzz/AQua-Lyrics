import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import 'collection.dart';
import 'consensus.dart';
import 'lrclib.dart';
import 'lyrics.dart';
import 'netease.dart';
import 'romaji.dart';
import 'romanize.dart';
import 'search.dart';
import 'web.dart';

export 'search.dart' show LyricsChoice;

/// Builds a library entry from the file's tags.
Song readSong(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final fallback = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
  try {
    final data = readMetadata(File(path), getImage: false);
    final title = data.title?.trim() ?? '';
    return Song(
      path,
      title: title.isEmpty ? fallback : title,
      artist: data.artist?.trim() ?? '',
      duration: data.duration,
    );
  } catch (_) {
    // Unsupported tag format: the file can still be played.
    return Song(path, title: fallback);
  }
}

/// Reads many files without freezing the screen.
Future<List<Song>> readSongs(List<String> paths) =>
    Isolate.run(() => [for (final path in paths) readSong(path)]);

const _audio = {
  'mp3', 'm4a', 'm4b', 'aac', 'flac', 'wav', 'ogg', 'oga', 'opus', 'wma', //
  'aiff', 'aif', 'alac', 'ape', 'wv', 'mka', 'amr', 'caf', 'dsf', 'dff', //
  'mpc', 'tta', 'ac3', 'weba',
};

/// Every audio file in [folder] and the folders inside it.
Future<List<String>> audioFilesIn(String folder) async {
  final found = <String>[];
  await Directory(folder)
      .list(recursive: true, followLinks: false)
      // A folder we may not open must not end the whole search.
      .handleError((Object _) {}, test: (e) => e is FileSystemException)
      .forEach((entry) {
        final type = entry.path.split('.').last.toLowerCase();
        if (entry is File && _audio.contains(type)) found.add(entry.path);
      });
  return found..sort();
}

/// Cover picture stored in the file, if any.
Uint8List? readArtwork(String path) {
  try {
    final pictures = readMetadata(File(path), getImage: true).pictures;
    return pictures.isEmpty ? null : pictures.first.bytes;
  } catch (_) {
    return null;
  }
}

abstract class LyricsSource {
  Future<List<LyricLine>> load(Song song);
  Future<void> save(Song song, List<LyricLine> lines);

  /// Removes the saved copy. Never touches the audio file or a .lrc file.
  Future<void> delete(Song song);

  /// Romaji that people have written for the song with these [lines].
  Future<List<Sheet>> romaji(Song song, List<String> lines);

  Future<List<LyricsChoice>> search(String query);
}

/// Saved lyrics, one JSON file per song, with fallbacks when none is saved.
class LyricsStore implements LyricsSource {
  LyricsStore(this.root, {this.japaneseWords});

  final Directory root;
  final List<String> Function(String line)? japaneseWords;

  Future<File> _saved(Song song) async {
    final size = await File(song.path).length();
    // Name plus size stays stable when a phone copies the file elsewhere.
    final key = base64Url.encode(utf8.encode('${song.fileName}|$size'));
    final short = key.length > 180 ? key.substring(key.length - 180) : key;
    return File('${root.path}/lyrics/$short.json');
  }

  @override
  Future<void> save(Song song, List<LyricLine> lines) async {
    final file = await _saved(song);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode([for (final l in lines) l.toJson()]));
  }

  @override
  Future<void> delete(Song song) async {
    final file = await _saved(song);
    if (await file.exists()) await file.delete();
  }

  /// Priority: your saved copy, then timed lyrics (.lrc file, tags, online),
  /// then untimed ones (.lrc file, tags, online). Throws [Unreachable] if
  /// nothing was found and a service could not be asked.
  @override
  Future<List<LyricLine>> load(Song song) async {
    final saved = await _saved(song);
    if (await saved.exists()) {
      final data = jsonDecode(await saved.readAsString()) as List;
      return [
        for (final j in data) LyricLine.fromJson(j as Map<String, dynamic>),
      ];
    }

    // Words from your own files that carry no timing.
    var own = <LyricLine>[];
    final sidecar = File(
      song.path.replaceFirst(RegExp(r'\.[^./\\]+$'), '.lrc'),
    );
    if (await sidecar.exists()) {
      try {
        own = parseLyrics(await sidecar.readAsString());
        if (isSynced(own)) return own;
      } on FileSystemException {
        // Not UTF-8 or not readable: try the other sources.
      }
    }

    String? tags;
    try {
      tags = readMetadata(File(song.path), getImage: false).lyrics;
    } catch (_) {
      tags = null;
    }
    final embedded = parseLyrics(tags ?? '');
    if (isSynced(embedded)) return embedded;
    if (own.isEmpty) own = embedded;

    Unreachable? failure;
    Future<T?> ask<T>(Future<T?> source) async {
      try {
        return await source;
      } on Unreachable catch (e) {
        failure = e;
        return null;
      }
    }

    // Both services at once: more uploads make a better judgement of timing.
    final (first, second) = await (
      ask(
        fetchLyrics(
          title: song.title,
          artist: song.artist,
          duration: song.duration,
        ),
      ),
      ask(_fromNetease(song)),
    ).wait;
    final timed = consensus([
      for (final text in first?.timed ?? const <String>[]) parseLyrics(text),
      ...?second,
    ]);
    if (timed.isNotEmpty) return timed;
    if (own.isNotEmpty) return own;
    final words = parseLyrics(first?.plain ?? '');
    if (words.isNotEmpty) return words;
    final other = second == null || second.isEmpty
        ? <LyricLine>[]
        : second.first;
    if (other.isEmpty && failure != null) throw failure!;
    return other;
  }

  /// NetEase's results for a song, and those that are surely it. Its search is
  /// easily thrown off, by accents or a title spelled in romaji, so plainer
  /// queries follow until one holds the song.
  Future<({List<NeteaseSong> sure, List<NeteaseSong> all})> _onNetease(
    Song song,
  ) async {
    final names = searchNames(song.title, song.artist);
    final all = <int, NeteaseSong>{};
    var sure = <NeteaseSong>[];
    for (final query in {
      '${names.artist} ${names.title}',
      names.title,
      names.artist,
    }) {
      final plain = plainAccents(query).trim();
      if (plain.isEmpty) continue;
      for (final s in await searchNetease(plain)) {
        all[s.id] = s;
      }
      sure = sureNetease(
        [...all.values],
        title: names.title,
        artist: names.artist,
        duration: song.duration,
        read: (text) => readJapanese(text, japaneseWords),
      );
      if (sure.isNotEmpty) break;
    }
    return (sure: sure, all: [...all.values]);
  }

  /// Uploads of the same length. With none, the words alone of another, since
  /// timing made for another length would be wrong.
  Future<List<List<LyricLine>>> _fromNetease(Song song) async {
    final sure = (await _onNetease(song)).sure;
    if (sure.isEmpty) return [];
    final length = song.duration;
    final same = [
      for (final s in sure)
        if (length == null || (s.duration - length).inSeconds.abs() <= 3) s,
    ];
    if (same.isEmpty) {
      final other = await neteaseLyrics(sure.first.id);
      return [
        [
          for (final l in other.lines)
            if (l.text.isNotEmpty) LyricLine(l.text),
        ],
      ];
    }
    final found = await Future.wait([
      for (final s in same.take(3)) neteaseLyrics(s.id),
    ]);
    return [for (final f in found) f.lines];
  }

  @override
  Future<List<Sheet>> romaji(Song song, List<String> lines) async {
    final sheets = <Sheet>[];
    try {
      sheets.addAll(await fetchRomaji(title: song.title, artist: song.artist));
    } on Unreachable catch (e) {
      debugPrint('$e');
    }

    final names = searchNames(song.title, song.artist);
    final ours = {
      for (final line in lines)
        if (letters(line).isNotEmpty) letters(line),
    };
    try {
      final (:sure, :all) = await _onNetease(song);
      final likely = [
        ...sure,
        ...all.where(
          (s) =>
              !sure.contains(s) &&
              (alike(s.artist, names.artist) ||
                  letters(s.title) == letters(names.title)),
        ),
      ];
      final found = await Future.wait([
        for (final s in likely.take(6)) neteaseLyrics(s.id),
      ]);
      for (final f in found) {
        // Only an upload of these same words belongs to this song.
        final theirs = {for (final (line, _) in f.romaji) letters(line)};
        if (ours.where(theirs.contains).length >= ours.length * 0.3) {
          sheets.add(f.romaji);
        }
      }
    } on Unreachable catch (e) {
      debugPrint('$e');
    }
    return sheets;
  }

  @override
  Future<List<LyricsChoice>> search(String query) async {
    if (query.isEmpty) return [];
    final choices = <LyricsChoice>[];
    Unreachable? failure;
    try {
      for (final m in await searchLrclib({'q': query})) {
        final words = (m['syncedLyrics'] ?? m['plainLyrics']) as String?;
        if (words == null) continue;
        final lines = parseLyrics(words);
        choices.add(
          LyricsChoice(
            title: '${m['trackName']}',
            artist: '${m['artistName']}',
            source: 'LRCLIB',
            duration: Duration(seconds: (m['duration'] as num? ?? 0).round()),
            preview: lines,
            fetch: () async => lines,
          ),
        );
      }
    } on Unreachable catch (e) {
      failure = e;
    }
    try {
      for (final s in await searchNetease(plainAccents(query))) {
        choices.add(
          LyricsChoice(
            title: s.title,
            artist: s.artist,
            source: 'NetEase',
            duration: s.duration,
            fetch: () async => (await neteaseLyrics(s.id)).lines,
          ),
        );
      }
    } on Unreachable catch (e) {
      failure = e;
    }
    if (choices.isEmpty && failure != null) throw failure;
    return choices;
  }
}
