import 'dart:async';

import 'package:auto_lyrics_player/collection.dart';
import 'package:auto_lyrics_player/engine.dart';
import 'package:auto_lyrics_player/library.dart';
import 'package:auto_lyrics_player/lyrics.dart';
import 'package:auto_lyrics_player/romaji.dart';

/// Plays nothing; remembers what it was asked to do.
class SilentEngine implements AudioEngine {
  String? opened;
  bool stopped = false;

  @override
  Stream<Duration> get positions => const Stream.empty();
  @override
  Stream<Duration> get durations => const Stream.empty();
  @override
  Stream<bool> get playingChanges => const Stream.empty();
  @override
  Stream<bool> get completions => const Stream.empty();
  @override
  Duration position = Duration.zero;

  @override
  Future<void> open(String path) async => opened = path;
  @override
  Future<void> playOrPause() async => toggled++;
  int toggled = 0;
  int restarted = 0;
  @override
  Future<void> restart() async => restarted++;
  @override
  Future<void> seek(Duration value) async => position = value;
  @override
  Future<void> stop() async => stopped = true;
  double volume = 100;
  @override
  Future<void> setVolume(double value) async => volume = value;
  @override
  void dispose() {}
}

/// Lyrics kept in memory.
class MemoryLyrics implements LyricsSource {
  final saved = <String, List<LyricLine>>{};
  List<Sheet> written = [];
  List<LyricsChoice> choices = [];
  Exception? failure;

  @override
  Future<List<Sheet>> romaji(Song song, List<String> lines) async => written;
  @override
  Future<List<LyricsChoice>> search(String query) async => choices;

  @override
  Future<List<LyricLine>> load(Song song) async {
    if (failure != null) throw failure!;
    return saved[song.path] ?? [];
  }

  @override
  Future<void> save(Song song, List<LyricLine> lines) async =>
      saved[song.path] = lines;
  @override
  Future<void> delete(Song song) async => saved.remove(song.path);
}
