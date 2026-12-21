import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'lyric_tile.dart';

/// Synced lyrics, three at a time: the previous, current and next line.
///
/// It follows the music, and can be swiped or scrolled to look around.
/// Give it a new key when the lines change.
class LineSlider extends StatefulWidget {
  const LineSlider({super.key, required this.app, this.onMenu});

  final AppController app;
  final void Function(int line, Offset where)? onMenu;

  @override
  State<LineSlider> createState() => _LineSliderState();
}

class _LineSliderState extends State<LineSlider> {
  // Page 0 stands for the time before the first line, so line i is page i + 1.
  late final _pages = PageController(
    viewportFraction: 1 / 3,
    initialPage: app.active.value + 1,
  );

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.active.addListener(_follow);
  }

  @override
  void dispose() {
    app.active.removeListener(_follow);
    _pages.dispose();
    super.dispose();
  }

  void _follow() => _show(app.active.value + 1);

  void _show(int page) {
    if (!_pages.hasClients) return;
    _pages.animateToPage(
      page.clamp(0, app.lines.length),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  /// One wheel notch moves one line.
  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _show(_pages.page!.round() + event.scrollDelta.dy.sign.toInt());
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keep the three lines close together in the middle of the screen. Larger
    // text needs more room for its three lines.
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: 330 * app.settings.lyricsScale,
        ),
        child: _slider(context),
      ),
    );
  }

  Widget _slider(BuildContext context) {
    return ScrollConfiguration(
      // Let a mouse drag it too.
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: PointerDeviceKind.values.toSet(),
        scrollbars: false,
      ),
      child: ListenableBuilder(
        listenable: app.active,
        builder: (context, _) => PageView.builder(
          controller: _pages,
          scrollDirection: Axis.vertical,
          itemCount: app.lines.length + 1,
          itemBuilder: (context, page) => Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: _wheel,
            child: _slot(context, page - 1),
          ),
        ),
      ),
    );
  }

  Widget _slot(BuildContext context, int i) {
    final active = app.active.value;
    if (i < 0) {
      return Center(
        child: Icon(
          Icons.music_note,
          size: 32,
          color: Theme.of(context).colorScheme.outline,
        ),
      );
    }
    final line = app.lines[i];
    final look = LyricLook.of(app.settings);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      // A long line shrinks to fit its third of the space.
      child: LayoutBuilder(
        builder: (context, box) => Align(
          alignment: look.left ? Alignment.centerLeft : Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: look.left ? Alignment.centerLeft : Alignment.center,
            child: SizedBox(
              width: box.maxWidth,
              child: LyricTile(
                line: line,
                roman: line.roman ?? app.pronunciations[i],
                look: look,
                active: i == active,
                dim: i != active,
                onMenu: widget.onMenu == null
                    ? null
                    : (where) => widget.onMenu!(i, where),
                onTap: line.ms == null
                    ? null
                    : () => app.engine.seek(Duration(milliseconds: line.ms!)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
