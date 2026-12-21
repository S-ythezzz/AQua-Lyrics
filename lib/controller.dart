import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'collection.dart';
import 'engine.dart';
import 'library.dart';
import 'lyrics.dart';
import 'play_queue.dart';
import 'romaji.dart';
import 'romanize.dart';
import 'settings.dart';
import 'web.dart';

/// Matching romaji to every line takes long enough to freeze the screen, so it
/// runs on the side. A function of its own, so only its arguments are copied.
Future<List<String?>> _mergeAside(
  List<String> texts,
  List<String?> guesses,
  List<Sheet> written,
  Map<String, List<bool>>? fixed,
) => Isolate.run(
  () => preferWritten(
    texts,
    guesses,
    written,
    fixed: fixed == null ? null : (line) => fixed[line]!,
  ),
);

/// The app's state: library, playback queue and the current song's lyrics.
class AppController extends ChangeNotifier {
  AppController({
    required this.engine,
    required this.lyrics,
    Collection? collection,
    this.dataDir,
    this.japaneseWords,
    this.fixedWords,
    this.artworkReader,
    Settings? settings,
    Random? random,
  }) : collection = collection ?? Collection(),
       settings = settings ?? Settings(),
       _queue = PlayQueue(random: random) {
    _queue
      ..shuffle = this.settings.shuffle
      ..repeat = this.settings.repeat;
    volume.value = this.settings.volume;
    if (this.settings.volume != 100) engine.setVolume(this.settings.volume);
    _subscriptions.addAll([
      engine.positions.listen(_onPosition),
      engine.durations.listen((d) => duration.value = d),
      engine.playingChanges.listen((p) {
        playing = p;
        notifyListeners();
      }),
      engine.completions.listen((done) {
        if (done && autoAdvance) finished();
      }),
    ]);
  }

  final AudioEngine engine;
  final LyricsSource lyrics;
  final Collection collection;
  final Settings settings;

  /// Where the library is kept. Null keeps it in memory only.
  final Directory? dataDir;
  final List<String> Function(String line)? japaneseWords;

  /// Which of those words are read as written, whatever uploaded romaji says.
  final List<bool> Function(String line)? fixedWords;
  final Uint8List? Function(String path)? artworkReader;

  // Separate from notifyListeners: these change many times a second.
  final position = ValueNotifier(Duration.zero);
  final duration = ValueNotifier(Duration.zero);
  final active = ValueNotifier(-1);

  Song? current;
  final PlayQueue _queue;
  List<LyricLine> lines = [];
  List<String?> pronunciations = [];
  Uint8List? artwork;
  bool loading = false;

  /// No lyrics because a service could not be asked, so trying again may help.
  bool unreachable = false;
  bool playing = false;

  /// Off while the editor is open, so the song does not change underneath it.
  bool autoAdvance = true;

  /// Something that went wrong, for the screen to show once.
  String? problem;

  int _request = 0;
  Future<void> _writing = Future.value();
  final _subscriptions = <StreamSubscription>[];

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    engine.dispose();
    super.dispose();
  }

  /// Set while the engine changes songs: what it reports is still the old one.
  bool _opening = false;

  void _onPosition(Duration p) {
    if (_opening) return;
    position.value = p;
    active.value = activeLine(lines, p.inMilliseconds);
  }

  /// Romaji for the current song found online.
  List<Sheet> _written = [];

  List<String?> romanizeText(List<String> texts) => preferWritten(
    texts,
    romanizeLines(texts, japaneseWords),
    _written,
    fixed: fixedWords,
  );

  void _setLines(List<LyricLine> value) {
    lines = value;
    pronunciations = romanizeText([for (final l in value) l.text]);
    active.value = activeLine(value, position.value.inMilliseconds);
  }

  // Library and playlists.

  Future<void> _persist() {
    notifyListeners();
    final dir = dataDir;
    if (dir == null) return Future.value();
    // One write at a time.
    return _writing = _writing.then((_) => collection.save(dir)).catchError((
      Object e,
    ) {
      problem = 'Could not save the library: $e';
      notifyListeners();
    });
  }

  Future<int> addSongs(Iterable<Song> songs) async {
    final added = collection.add(songs);
    await _persist();
    if (current == null && added.isNotEmpty) {
      await play(added.first, collection.songs);
    }
    return added.length;
  }

  Future<void> editSong(Song song, String title, String artist) async {
    collection.edit(song, title: title, artist: artist);
    await _persist();
    // Corrected names may find the lyrics that were missing.
    if (current?.path == song.path && lines.isEmpty && !loading) {
      await reloadLyrics();
    }
  }

  Future<void> removeSong(Song song) => removeSongs([song]);

  Future<void> removeSongs(List<Song> songs) async {
    final paths = {for (final s in songs) s.path};
    for (final song in songs) {
      collection.remove(song);
    }
    _queue.remove(paths);
    if (paths.contains(current?.path)) {
      _request++;
      current = null;
      artwork = null;
      loading = false;
      _written = [];
      position.value = Duration.zero;
      duration.value = Duration.zero;
      _setLines([]);
      await engine.stop();
    }
    await _persist();
  }

  Future<void> sortBy(SortBy sort, {bool? reversed}) {
    collection.sort = sort;
    collection.reversed = reversed ?? collection.reversed;
    return _persist();
  }

  Future<Playlist> createPlaylist(String name) async {
    final created = collection.createPlaylist(name);
    await _persist();
    return created;
  }

  Future<void> renamePlaylist(Playlist p, String name) {
    if (name.trim().isNotEmpty) p.name = name.trim();
    return _persist();
  }

  Future<void> deletePlaylist(Playlist p) {
    collection.deletePlaylist(p);
    return _persist();
  }

  Future<void> addToPlaylist(Playlist p, Song song) =>
      addAllToPlaylist(p, [song]);

  Future<void> addAllToPlaylist(Playlist p, List<Song> songs) {
    for (final song in songs) {
      collection.addToPlaylist(p, song);
    }
    return _persist();
  }

  Future<void> removeFromPlaylist(Playlist p, Song song) =>
      removeAllFromPlaylist(p, [song]);

  Future<void> removeAllFromPlaylist(Playlist p, List<Song> songs) {
    final paths = {for (final s in songs) s.path};
    p.paths.removeWhere(paths.contains);
    return _persist();
  }

  // Playback.

  Future<void> play(Song song, [List<Song>? songs]) async {
    if (songs != null) _queue.songs = songs;
    _queue.choose(song);
    await _start(song);
  }

  Future<void> _start(Song song) async {
    final request = ++_request;
    current = song;
    artwork = null;
    loading = true;
    unreachable = false;
    position.value = Duration.zero;
    // From the file's tags, so the last song's length is not shown meanwhile.
    duration.value = song.duration ?? Duration.zero;
    _written = [];
    _setLines([]);
    _opening = true;
    notifyListeners();

    if (dataDir != null && !File(song.path).existsSync()) {
      loading = false;
      _opening = false;
      problem = 'File not found: ${song.fileName}';
      await engine.stop();
      notifyListeners();
      return;
    }
    await engine.open(song.path);
    // A later choice took over while this one was opening.
    if (request != _request) return;
    _opening = false;
    artwork = artworkReader?.call(song.path);
    await _loadLyrics(song, request);
  }

  Future<void> _loadLyrics(Song song, int request) async {
    var found = <LyricLine>[];
    try {
      found = await lyrics.load(song);
    } on Unreachable catch (e) {
      if (request == _request) unreachable = true;
      debugPrint('$e');
    } catch (e) {
      debugPrint('Lyrics failed: $e');
    }
    // The user may have switched songs while this was loading.
    if (request != _request) return;
    loading = false;
    _setLines(found);
    notifyListeners();
    await _loadRomaji(song, request);
  }

  /// Improves the automatic pronunciations after the lyrics are on screen.
  Future<void> _loadRomaji(Song song, int request) async {
    final texts = [for (final l in lines) l.text];
    if (!texts.any(hasForeignScript)) return;
    var written = <Sheet>[];
    try {
      written = await lyrics.romaji(song, texts);
    } catch (e) {
      debugPrint('Romaji failed: $e');
    }
    if (request != _request || written.isEmpty) return;
    final guesses = romanizeLines(texts, japaneseWords);
    final settled = fixedWords;
    final merged = await _mergeAside(
      texts,
      guesses,
      written,
      settled == null ? null : {for (final text in texts) text: settled(text)},
    );
    // The song or its words may have changed meanwhile.
    if (request != _request ||
        !listEquals(texts, [for (final l in lines) l.text])) {
      return;
    }
    _written = written;
    pronunciations = merged;
    notifyListeners();
  }

  bool get hasNext => current != null && _queue.hasNext;

  Future<void> next() async {
    if (current == null) return;
    final song = _queue.next();
    if (song != null) await _start(song);
  }

  /// The song ran to its end.
  Future<void> finished() =>
      _queue.repeat == Repeat.one ? engine.restart() : next();

  /// Plays or pauses. With nothing loaded yet, starts the library.
  Future<void> playOrPause() async {
    if (current != null) return engine.playOrPause();
    final songs = collection.view(null);
    if (songs.isEmpty) return;
    _queue.songs = songs;
    if (!_queue.shuffle) return play(songs.first);
    final song = _queue.next();
    if (song != null) await _start(song);
  }

  bool get shuffle => _queue.shuffle;
  Repeat get repeat => _queue.repeat;

  void toggleShuffle() {
    _queue.shuffle = !_queue.shuffle;
    settings.update(() => settings.shuffle = _queue.shuffle);
    notifyListeners();
  }

  /// Off, the whole list, this song, and round again.
  void cycleRepeat() {
    _queue.repeat = Repeat.values[(repeat.index + 1) % Repeat.values.length];
    settings.update(() => settings.repeat = _queue.repeat);
    notifyListeners();
  }

  /// Restarts the song, or goes back one if it has only just begun.
  Future<void> previous() async {
    final song = position.value.inSeconds < 3 ? _queue.previous() : null;
    if (song != null) {
      await _start(song);
    } else {
      await engine.seek(Duration.zero);
    }
  }

  /// From 0 to 100.
  final volume = ValueNotifier(100.0);
  double _unmuted = 100;

  Future<void> setVolume(double value) {
    volume.value = value.clamp(0, 100);
    // Saved without redrawing: the slider listens to [volume].
    settings.volume = volume.value;
    settings.save();
    return engine.setVolume(volume.value);
  }

  Future<void> toggleMute() {
    if (volume.value == 0) return setVolume(_unmuted);
    _unmuted = volume.value;
    return setVolume(0);
  }

  /// Jumps forward, or back when [by] is negative.
  Future<void> seekBy(Duration by) async {
    if (current == null) return;
    var target = position.value + by;
    if (target < Duration.zero) target = Duration.zero;
    final end = duration.value;
    if (end > Duration.zero && target > end) target = end;
    // Set at once, so quick presses add up.
    _onPosition(target);
    await engine.seek(target);
  }

  // Lyrics.

  Future<void> saveLyrics(Song song, List<LyricLine> value) async {
    if (value.isEmpty) return deleteLyrics(song);
    await lyrics.save(song, value);
    if (current?.path != song.path) return;
    final reworded = !listEquals(
      [for (final l in lines) l.text],
      [for (final l in value) l.text],
    );
    unreachable = false;
    _setLines(value);
    notifyListeners();
    // New words may have romaji online that the old ones did not.
    if (reworded) await _loadRomaji(song, _request);
  }

  /// Drops the saved copy and looks the lyrics up again.
  Future<void> deleteLyrics(Song song) async {
    await lyrics.delete(song);
    if (current?.path == song.path) await reloadLyrics();
  }

  /// Looks up the current song's lyrics from the start.
  Future<void> reloadLyrics() async {
    final song = current;
    if (song == null) return;
    final request = ++_request;
    loading = true;
    unreachable = false;
    _written = [];
    _setLines([]);
    notifyListeners();
    await _loadLyrics(song, request);
  }
}
