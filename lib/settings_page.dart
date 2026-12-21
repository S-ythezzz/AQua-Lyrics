import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'settings.dart';
import 'window.dart';

/// Opens the customize panel: a sheet at the side on wide windows, so the
/// changes can be watched as they are made.
Future<void> showCustomize(BuildContext context, AppController app) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.12),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        elevation: 4,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: SizedBox(
          width: 400,
          height: double.infinity,
          child: SafeArea(child: CustomizePanel(app: app, onClose: () => Navigator.pop(context))),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      ),
      child: child,
    ),
  );
}

/// Every choice about how the player looks, in one list.
class CustomizePanel extends StatelessWidget {
  const CustomizePanel({super.key, required this.app, this.onClose});

  final AppController app;
  final VoidCallback? onClose;

  Settings get s => app.settings;

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _choice<T>(
    List<T> values,
    T current,
    String Function(T) label,
    void Function(T) set,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(label(v)),
            selected: v == current,
            onSelected: (_) => s.update(() => set(v)),
          ),
      ],
    ),
  );

  Widget _switch(String label, bool value, void Function(bool) set) =>
      SwitchListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(label),
        value: value,
        onChanged: (v) => s.update(() => set(v)),
      );

  Widget _swatches(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final a in Accent.values)
            if (a != Accent.song)
              Tooltip(
                message: a.label,
                child: InkResponse(
                  onTap: () => s.update(() => s.accent = a),
                  radius: 24,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: a.color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: a == s.accent
                            ? colors.onSurface
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: a == s.accent
                        ? const Icon(Icons.check, color: Colors.white, size: 20)
                        : null,
                  ),
                ),
              ),
          ChoiceChip(
            avatar: const Icon(Icons.album, size: 18),
            label: Text(Accent.song.label),
            selected: s.accent == Accent.song,
            onSelected: (_) => s.update(() => s.accent = Accent.song),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Customize',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(onPressed: s.reset, child: const Text('Reset')),
                if (onClose != null)
                  IconButton(
                    tooltip: 'Close',
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                _title(context, 'Theme'),
                _choice(
                  ThemeMode.values,
                  s.theme,
                  (m) => switch (m) {
                    ThemeMode.system => 'Follow device',
                    ThemeMode.light => 'Light',
                    ThemeMode.dark => 'Dark',
                  },
                  (v) => s.theme = v,
                ),
                _title(context, 'Accent colour'),
                _swatches(context),
                _title(context, 'Background'),
                _choice(Backdrop.values, s.backdrop, (v) => v.label,
                    (v) => s.backdrop = v),
                _title(context, 'Now playing'),
                _choice(NowPlaying.values, s.layout, (v) => v.label,
                    (v) => s.layout = v),
                _title(context, 'Cover'),
                _choice(CoverShape.values, s.coverShape, (v) => v.label,
                    (v) => s.coverShape = v),
                _switch('Show the AQua character when a song has no cover',
                    s.mascot, (v) => s.mascot = v),
                _title(context, 'Lyrics'),
                _choice(LyricsStyle.values, s.lyricsStyle, (v) => v.label,
                    (v) => s.lyricsStyle = v),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(
                    children: [
                      const Text('Text size'),
                      Expanded(
                        child: Slider(
                          min: 0.8,
                          max: 1.6,
                          divisions: 8,
                          label: '${(s.lyricsScale * 100).round()}%',
                          value: s.lyricsScale,
                          onChanged: (v) => s.update(() => s.lyricsScale = v),
                        ),
                      ),
                    ],
                  ),
                ),
                _switch('Align to the left', s.lyricsLeft, (v) => s.lyricsLeft = v),
                _switch('Show the original writing', s.showOriginal, (v) {
                  s.showOriginal = v;
                  // One of the two must stay.
                  if (!v && !s.showRoman) s.showRoman = true;
                }),
                _switch('Show the pronunciation', s.showRoman, (v) {
                  s.showRoman = v;
                  if (!v && !s.showOriginal) s.showOriginal = true;
                }),
                _switch('Highlight the current line', s.highlight,
                    (v) => s.highlight = v),
                _title(context, 'Window'),
                _switch('Start in full screen (F11 toggles it)', s.fullScreen,
                    (v) {
                  s.fullScreen = v;
                  WindowControl.setFullScreen(v);
                }),
                _title(context, 'Library'),
                _switch('Show the library', s.showLibrary, (v) => s.showLibrary = v),
                _switch('Library on the right', s.libraryOnRight,
                    (v) => s.libraryOnRight = v),
                _switch('Compact song list', s.compact, (v) => s.compact = v),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
