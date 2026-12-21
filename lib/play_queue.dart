import 'dart:math';

import 'collection.dart';

enum Repeat { off, all, one }

/// Which song comes next and which came before, in list order or shuffled.
///
/// Shuffled, every song is played once before any comes round again, and at
/// least [gap] other songs are heard before one repeats (fewer only when the
/// list is too short for that).
class PlayQueue {
  PlayQueue({Random? random}) : _random = random ?? Random();

  static const gap = 10;
  final Random _random;

  List<Song> _songs = [];

  /// What has been played while shuffled, oldest first.
  final List<Song> _heard = [];

  /// Where in [_heard] we are; earlier than the end after going back.
  int _at = -1;

  /// Songs not yet played in this shuffled round.
  final Set<String> _left = {};

  Song? _current;
  Song? get current => _current;

  Repeat repeat = Repeat.off;

  bool _shuffle = false;
  bool get shuffle => _shuffle;
  set shuffle(bool value) {
    if (value == _shuffle) return;
    _shuffle = value;
    _heard.clear();
    _at = -1;
    _fill();
    final current = _current;
    if (value && current != null) _hear(current);
  }

  /// Takes the songs to play from. A new list starts a new round; the same
  /// songs in another order do not.
  set songs(List<Song> value) {
    final before = {for (final s in _songs) s.path};
    _songs = [...value];
    if (before.length != _songs.length ||
        !_songs.every((s) => before.contains(s.path))) {
      _fill();
    }
  }

  void _fill() {
    _left
      ..clear()
      ..addAll([for (final s in _songs) s.path]);
    _left.remove(_current?.path);
  }

  /// The listener picked [song].
  void choose(Song song) {
    _current = song;
    _left.remove(song.path);
    if (_shuffle) _hear(song);
  }

  void _hear(Song song) {
    _heard.removeRange(_at + 1, _heard.length);
    _heard.add(song);
    _left.remove(song.path);
    if (_heard.length > 500) _heard.removeAt(0);
    _at = _heard.length - 1;
  }

  /// Forgets songs that left the library.
  void remove(Set<String> paths) {
    _songs.removeWhere((s) => paths.contains(s.path));
    _left.removeAll(paths);
    for (var i = _heard.length - 1; i >= 0; i--) {
      if (!paths.contains(_heard[i].path)) continue;
      _heard.removeAt(i);
      if (i <= _at) _at--;
    }
    if (paths.contains(_current?.path)) _current = null;
  }

  int get _index => _songs.indexWhere((s) => s.path == _current?.path);

  bool get hasNext {
    if (_songs.isEmpty) return false;
    if (_shuffle) {
      return _at + 1 < _heard.length ||
          _left.isNotEmpty ||
          repeat == Repeat.all;
    }
    final i = _index;
    return i >= 0 && (i + 1 < _songs.length || repeat == Repeat.all);
  }

  /// Moves on and returns the new song, or null at the end.
  Song? next() {
    if (!hasNext) return null;
    if (!_shuffle) return _current = _songs[(_index + 1) % _songs.length];
    if (_at + 1 < _heard.length) return _current = _heard[++_at];
    if (_left.isEmpty) _left.addAll([for (final s in _songs) s.path]);
    final recent = {
      for (final s in _heard.reversed.take(min(gap, _songs.length - 1))) s.path,
    };
    var ready = [
      for (final s in _songs)
        if (_left.contains(s.path) && !recent.contains(s.path)) s,
    ];
    if (ready.isEmpty) {
      ready = [
        for (final s in _songs)
          if (!recent.contains(s.path)) s,
      ];
    }
    final pick = (ready.isEmpty ? _songs : ready);
    choose(pick[_random.nextInt(pick.length)]);
    return _current;
  }

  /// Goes back and returns that song, or null at the start.
  Song? previous() {
    if (_shuffle) return _at > 0 ? _current = _heard[--_at] : null;
    final i = _index;
    if (i > 0) return _current = _songs[i - 1];
    if (i == 0 && repeat == Repeat.all && _songs.length > 1) {
      return _current = _songs.last;
    }
    return null;
  }
}
