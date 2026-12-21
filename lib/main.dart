import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'collection.dart';
import 'controller.dart';
import 'engine.dart';
import 'home_page.dart';
import 'library.dart';
import 'old_data.dart';
import 'settings.dart';
import 'src/rust/api/japanese.dart';
import 'src/rust/frb_generated.dart';
import 'window.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await RustLib.init();
  final dataDir = await getApplicationSupportDirectory();
  await adoptOldData(dataDir);
  List<String> words(String text) => [
    for (final word in japaneseWords(line: text)) word.text,
  ];
  List<bool> fixed(String text) => [
    for (final word in japaneseWords(line: text)) word.fixed,
  ];
  final settings = await Settings.load(dataDir);
  await WindowControl.setFullScreen(settings.fullScreen);
  final app = AppController(
    engine: MediaKitEngine(),
    settings: settings,
    lyrics: LyricsStore(dataDir, japaneseWords: words),
    collection: await Collection.load(dataDir),
    dataDir: dataDir,
    japaneseWords: words,
    fixedWords: fixed,
    artworkReader: readArtwork,
  );
  runApp(LyricsPlayerApp(app: app));
}

class LyricsPlayerApp extends StatefulWidget {
  const LyricsPlayerApp({super.key, required this.app});

  final AppController app;

  @override
  State<LyricsPlayerApp> createState() => _LyricsPlayerAppState();
}

class _LyricsPlayerAppState extends State<LyricsPlayerApp> {
  /// The accent taken from the playing song, when that is the chosen accent.
  Color? _songColor;
  Object? _for;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    _matchSong(first: true);
    app.addListener(_matchSong);
    app.settings.addListener(_matchSong);
  }

  @override
  void dispose() {
    app.removeListener(_matchSong);
    app.settings.removeListener(_matchSong);
    super.dispose();
  }

  void _matchSong({bool first = false}) {
    if (app.settings.accent != Accent.song) return;
    final song = app.current;
    final art = app.artwork;
    final key = (song?.path, art);
    if (key == _for) return;
    _for = key;
    void use(Color? color) {
      if (first) {
        _songColor = color;
      } else if (mounted) {
        setState(() => _songColor = color);
      }
    }

    // At once from the song's name; then, if it has a cover, from the cover.
    use(song == null ? null : songColor(song.title));
    if (art != null) {
      ColorScheme.fromImageProvider(provider: MemoryImage(art)).then((scheme) {
        if (mounted && _for == key) setState(() => _songColor = scheme.primary);
      }, onError: (_) {});
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.settings,
    builder: (context, _) {
      final settings = app.settings;
      final seed = settings.accent == Accent.song
          ? _songColor ?? Accent.sakura.color
          : settings.accent.color;
      return MaterialApp(
        title: 'AQua Lyrics',
        debugShowCheckedModeBanner: false,
        themeMode: settings.theme,
        theme: appTheme(Brightness.light, seed),
        darkTheme: appTheme(Brightness.dark, seed),
        home: HomePage(app: app),
      );
    },
  );
}
