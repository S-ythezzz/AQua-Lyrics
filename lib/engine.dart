import 'package:media_kit/media_kit.dart';

/// What the app needs from an audio player. Tests supply a silent one.
abstract class AudioEngine {
  Stream<Duration> get positions;
  Stream<Duration> get durations;
  Stream<bool> get playingChanges;
  Stream<bool> get completions;
  Duration get position;

  /// Loads the song and starts it, in place of whatever was playing.
  Future<void> open(String path);
  Future<void> playOrPause();

  /// Plays the loaded song again from the start.
  Future<void> restart();
  Future<void> seek(Duration position);
  Future<void> stop();

  /// From 0 to 100.
  Future<void> setVolume(double volume);
  void dispose();
}

class MediaKitEngine implements AudioEngine {
  MediaKitEngine() {
    // Closing and reopening the sound device between songs is heard as a
    // stutter, on Bluetooth most of all.
    _ready = _native.setProperty('gapless-audio', 'yes');
  }

  final _player = Player();
  late final Future<void> _ready;
  Future<void> _last = Future.value();

  /// Whether a song is loaded that the next one can take the place of.
  bool _loaded = false;

  NativePlayer get _native => _player.platform as NativePlayer;

  @override
  Stream<Duration> get positions => _player.stream.position;
  @override
  Stream<Duration> get durations => _player.stream.duration;
  @override
  Stream<bool> get playingChanges => _player.stream.playing;
  @override
  Stream<bool> get completions => _player.stream.completed;
  @override
  Duration get position => _player.state.position;

  /// One at a time, in the order asked.
  Future<void> _queued(Future<void> Function() work) =>
      _last = _last.then((_) => work(), onError: (_) => work());

  @override
  Future<void> open(String path) => _queued(() async {
    await _ready;
    if (!_loaded) {
      await _player.open(Media(path));
      _loaded = true;
    } else {
      // Not Player.open: it stops first, which closes the sound device.
      await _native.command(['loadfile', path, 'replace']);
      await _native.setProperty('pause', 'no');
    }
  });

  // Not Player.playOrPause: after pausing with it, the player stops reporting
  // changes until resumed, so a song chosen meanwhile would show as paused.
  @override
  Future<void> playOrPause() =>
      _player.state.completed ? restart() : _native.command(['cycle', 'pause']);

  @override
  Future<void> restart() async {
    await _player.seek(Duration.zero);
    await _native.setProperty('pause', 'no');
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() => _queued(() async {
    _loaded = false;
    await _player.stop();
  });

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);
  @override
  void dispose() => _player.dispose();
}
