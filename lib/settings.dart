import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'play_queue.dart';

enum Accent {
  sakura('Sakura', Color(0xffe0559a)),
  aqua('Aqua', Color(0xff1fa9d6)),
  violet('Violet', Color(0xff7c5cff)),
  mint('Mint', Color(0xff23a078)),
  sunset('Sunset', Color(0xffee7a2b)),
  crimson('Crimson', Color(0xffd23f55)),

  /// Taken from the cover of whatever is playing.
  song('Match the song', Color(0xffe0559a));

  const Accent(this.label, this.color);

  final String label;
  final Color color;
}

enum Backdrop {
  plain('Plain'),
  glow('Glow'),
  cover('Blurred cover');

  const Backdrop(this.label);

  final String label;
}

enum NowPlaying {
  both('Cover and lyrics'),
  lyrics('Lyrics only'),
  cover('Cover only');

  const NowPlaying(this.label);

  final String label;
}

enum CoverShape {
  rounded('Rounded'),
  square('Square'),
  vinyl('Vinyl');

  const CoverShape(this.label);

  final String label;
}

enum LyricsStyle {
  threeLines('Three lines'),
  wholeSong('Whole song');

  const LyricsStyle(this.label);

  final String label;
}

/// How the player looks and behaves, kept between runs.
class Settings extends ChangeNotifier {
  Settings({this.dir});

  /// Where the choices are saved. Null keeps them in memory only.
  final Directory? dir;

  ThemeMode theme = ThemeMode.system;
  Accent accent = Accent.sakura;
  Backdrop backdrop = Backdrop.glow;
  NowPlaying layout = NowPlaying.both;
  CoverShape coverShape = CoverShape.rounded;

  /// The app's character in place of a missing cover.
  bool mascot = false;

  LyricsStyle lyricsStyle = LyricsStyle.threeLines;
  double lyricsScale = 1;
  bool lyricsLeft = false;
  bool showOriginal = true;
  bool showRoman = true;
  bool highlight = true;

  /// Whether the window fills the screen; the app starts that way.
  bool fullScreen = true;

  bool compact = false;
  bool showLibrary = true;
  bool libraryOnRight = false;

  bool shuffle = false;
  Repeat repeat = Repeat.off;
  double volume = 100;

  /// Applies a change, redraws whatever depends on it and saves.
  void update(void Function() change) {
    change();
    notifyListeners();
    save();
  }

  /// Puts the look back as it came. Playback choices are left alone.
  void reset() => update(() {
    final fresh = Settings();
    _read({
      ...fresh.toJson(),
      'shuffle': shuffle,
      'repeat': repeat.name,
      'volume': volume,
      'fullScreen': fullScreen,
    });
  });

  Map<String, dynamic> toJson() => {
    'theme': theme.name,
    'accent': accent.name,
    'backdrop': backdrop.name,
    'layout': layout.name,
    'coverShape': coverShape.name,
    'mascot': mascot,
    'lyricsStyle': lyricsStyle.name,
    'lyricsScale': lyricsScale,
    'lyricsLeft': lyricsLeft,
    'showOriginal': showOriginal,
    'showRoman': showRoman,
    'highlight': highlight,
    'fullScreen': fullScreen,
    'compact': compact,
    'showLibrary': showLibrary,
    'libraryOnRight': libraryOnRight,
    'shuffle': shuffle,
    'repeat': repeat.name,
    'volume': volume,
  };

  void _read(Map<String, dynamic> j) {
    T named<T extends Enum>(List<T> values, Object? name, T otherwise) =>
        values.asNameMap()[name] ?? otherwise;
    bool flag(String key, bool otherwise) =>
        j[key] is bool ? j[key] as bool : otherwise;
    double number(String key, double otherwise, double low, double high) =>
        j[key] is num
        ? (j[key] as num).toDouble().clamp(low, high)
        : otherwise;

    theme = named(ThemeMode.values, j['theme'], theme);
    accent = named(Accent.values, j['accent'], accent);
    backdrop = named(Backdrop.values, j['backdrop'], backdrop);
    layout = named(NowPlaying.values, j['layout'], layout);
    coverShape = named(CoverShape.values, j['coverShape'], coverShape);
    mascot = flag('mascot', mascot);
    lyricsStyle = named(LyricsStyle.values, j['lyricsStyle'], lyricsStyle);
    lyricsScale = number('lyricsScale', lyricsScale, 0.8, 1.6);
    lyricsLeft = flag('lyricsLeft', lyricsLeft);
    showOriginal = flag('showOriginal', showOriginal);
    showRoman = flag('showRoman', showRoman);
    highlight = flag('highlight', highlight);
    fullScreen = flag('fullScreen', fullScreen);
    compact = flag('compact', compact);
    showLibrary = flag('showLibrary', showLibrary);
    libraryOnRight = flag('libraryOnRight', libraryOnRight);
    shuffle = flag('shuffle', shuffle);
    repeat = named(Repeat.values, j['repeat'], repeat);
    volume = number('volume', volume, 0, 100);
  }

  static Future<Settings> load(Directory dir) async {
    final settings = Settings(dir: dir);
    try {
      final file = File('${dir.path}/settings.json');
      if (await file.exists()) {
        settings._read(
          jsonDecode(await file.readAsString()) as Map<String, dynamic>,
        );
      }
    } catch (e) {
      // A damaged file only costs the choices made so far.
      debugPrint('Settings not read: $e');
    }
    return settings;
  }

  Future<void>? _waiting;
  Future<void> _written = Future.value();

  /// Writes the file. Calls made while one is waiting share that write, so
  /// dragging a slider does not write for every step.
  Future<void> save() {
    final dir = this.dir;
    if (dir == null) return Future.value();
    return _waiting ??= _written = _written.then((_) async {
      _waiting = null;
      try {
        await dir.create(recursive: true);
        final draft = File('${dir.path}/settings.json.tmp');
        await draft.writeAsString(jsonEncode(toJson()), flush: true);
        await draft.rename('${dir.path}/settings.json');
      } catch (e) {
        debugPrint('Settings not saved: $e');
      }
    });
  }
}
