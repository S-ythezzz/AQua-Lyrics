import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'lyric_tile.dart';

/// Every line of the song in one scrolling list. With timed lyrics it
/// follows the music; without, it just shows them.
class LyricsList extends StatefulWidget {
  const LyricsList({super.key, required this.app, this.onMenu});

  final AppController app;
  final void Function(int line, Offset where)? onMenu;

  @override
  State<LyricsList> createState() => _LyricsListState();
}

class _LyricsListState extends State<LyricsList> {
  late final _keys = [for (final _ in app.lines) GlobalKey()];

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.active.addListener(_follow);
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(jump: true));
  }

  @override
  void dispose() {
    app.active.removeListener(_follow);
    super.dispose();
  }

  void _follow({bool jump = false}) {
    final i = app.active.value;
    if (i < 0 || i >= _keys.length) return;
    final context = _keys[i].currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignment: 0.4,
      duration: jump ? Duration.zero : const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = LyricLook.of(app.settings);
    return ListenableBuilder(
      listenable: app.active,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 120),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < app.lines.length; i++)
                  KeyedSubtree(
                    key: _keys[i],
                    child: LyricTile(
                      line: app.lines[i],
                      roman: app.lines[i].roman ?? app.pronunciations[i],
                      look: look,
                      active: i == app.active.value,
                      onTap: app.lines[i].ms == null
                          ? null
                          : () => app.engine.seek(
                              Duration(milliseconds: app.lines[i].ms!),
                            ),
                      onMenu: widget.onMenu == null
                          ? null
                          : (where) => widget.onMenu!(i, where),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
