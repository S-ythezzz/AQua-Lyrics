import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'backdrop.dart';
import 'controller.dart';
import 'library.dart';
import 'library_view.dart';
import 'lyrics_view.dart';
import 'player_bar.dart';
import 'settings_page.dart';
import 'shortcuts.dart';
import 'window.dart';

/// Wide screens show library and lyrics side by side; phones use two tabs.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.app});

  final AppController app;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  final _searchFocus = FocusNode();
  // Keeps the library's search and selection when it is hidden or moved.
  final _libraryKey = GlobalKey();
  ModalRoute<Object?>? _route;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.addListener(_report);
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    app.removeListener(_report);
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleFullScreen() {
    final settings = app.settings;
    settings.update(() => settings.fullScreen = !settings.fullScreen);
    WindowControl.setFullScreen(settings.fullScreen);
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _report() {
    final problem = app.problem;
    if (problem == null) return;
    app.problem = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _say(problem);
    });
  }

  Future<void> _addFiles() async {
    // FileType.any: the audio filter hides some formats on phones.
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty || !mounted) return;
    await _import([for (final file in picked) ?file.path]);
  }

  Future<void> _addFolder() async {
    final folder = await FilePicker.pickDirectory();
    if (folder == null || !mounted) return;
    // Android hands out a content address, which cannot be listed this way.
    if (!folder.isScheme('file')) {
      return _say('This device cannot read whole folders. Choose files.');
    }
    final found = await audioFilesIn(folder.toFilePath());
    if (!mounted) return;
    if (found.isEmpty) return _say('No audio files in that folder.');
    await _import(found);
  }

  Future<void> _import(List<String> paths) async {
    if (paths.length > 20) _say('Reading ${paths.length} files…');
    final added = await app.addSongs(await readSongs(paths));
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    _say(switch (added) {
      0 => 'Those songs are already in your library.',
      1 => 'Added 1 song.',
      _ => 'Added $added songs.',
    });
  }

  void _find() {
    setState(() => _tab = 0);
    _searchFocus.requestFocus();
  }

  /// The player's keys. They are left alone while a dialog or another page is
  /// open, or while text is being typed.
  KeyEventResult _onKey(KeyEvent event) {
    if (event is KeyUpEvent || _route?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final once = event is KeyDownEvent;
    final keyboard = HardwareKeyboard.instance;
    void Function()? action;

    if (key == LogicalKeyboardKey.mediaPlayPause) {
      action = app.playOrPause;
    } else if (key == LogicalKeyboardKey.f11) {
      action = () {
        if (once) _toggleFullScreen();
      };
    } else if (key == LogicalKeyboardKey.mediaTrackNext) {
      action = app.next;
    } else if (key == LogicalKeyboardKey.mediaTrackPrevious) {
      action = app.previous;
    } else if (isTyping()) {
      if (key == LogicalKeyboardKey.escape) {
        action = () => FocusManager.instance.primaryFocus?.unfocus();
      }
    } else if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        action = app.previous;
      } else if (key == LogicalKeyboardKey.arrowRight) {
        action = app.next;
      } else if (key == LogicalKeyboardKey.keyO) {
        action = _addFiles;
      } else if (key == LogicalKeyboardKey.keyF) {
        action = _find;
      }
    } else if (!keyboard.isAltPressed) {
      if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
        // Holding the key must not flicker between play and pause.
        action = () {
          if (once) app.playOrPause();
        };
      } else if (key == LogicalKeyboardKey.arrowLeft) {
        action = () => app.seekBy(const Duration(seconds: -5));
      } else if (key == LogicalKeyboardKey.arrowRight) {
        action = () => app.seekBy(const Duration(seconds: 5));
      } else if (key == LogicalKeyboardKey.arrowUp) {
        action = () => app.setVolume(app.volume.value + 5);
      } else if (key == LogicalKeyboardKey.arrowDown) {
        action = () => app.setVolume(app.volume.value - 5);
      } else if (key == LogicalKeyboardKey.keyM) {
        action = app.toggleMute;
      } else if (key == LogicalKeyboardKey.keyS) {
        action = () {
          if (once) app.toggleShuffle();
        };
      } else if (key == LogicalKeyboardKey.keyR) {
        action = () {
          if (once) app.cycleRepeat();
        };
      } else if (key == LogicalKeyboardKey.f1) {
        action = () => showShortcuts(context);
      }
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final library = LibraryView(
      app: app,
      onAddFiles: _addFiles,
      onAddFolder: _addFolder,
      searchFocus: _searchFocus,
    );
    final lyrics = LyricsView(app: app);
    return LayoutBuilder(
      builder: (context, size) {
        if (size.maxWidth >= 800) {
          return ListenableBuilder(
            listenable: app.settings,
            builder: (context, _) {
              final settings = app.settings;
              final panel = Visibility(
                key: _libraryKey,
                visible: settings.showLibrary,
                maintainState: true,
                child: SizedBox(
                  width: 380,
                  child: Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLow
                        .withValues(alpha: 0.72),
                    child: library,
                  ),
                ),
              );
              return BackdropView(
                app: app,
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  body: SafeArea(
                    child: Column(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              if (!settings.libraryOnRight) panel,
                              Expanded(child: lyrics),
                              if (settings.libraryOnRight) panel,
                            ],
                          ),
                        ),
                        PlayerBar(
                          app: app,
                          onCustomize: () => showCustomize(context, app),
                          onFullScreen: _toggleFullScreen,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        }
        return BackdropView(
          app: app,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: IndexedStack(
                index: _tab,
                children: [library, lyrics, CustomizePanel(app: app)],
              ),
            ),
            bottomNavigationBar: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlayerBar(
                  app: app,
                  showInfo: _tab == 0,
                  onOpen: () => setState(() => _tab = 1),
                ),
                NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.library_music_outlined),
                      selectedIcon: Icon(Icons.library_music),
                      label: 'Library',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.lyrics_outlined),
                      selectedIcon: Icon(Icons.lyrics),
                      label: 'Lyrics',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune),
                      label: 'Customize',
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
