import 'package:material_ui/material_ui.dart';

import 'collection.dart';
import 'controller.dart';
import 'editor_page.dart';
import 'line_dialog.dart';
import 'line_slider.dart';
import 'lyrics.dart';
import 'lyrics_list.dart';
import 'search_page.dart';
import 'settings.dart';
import 'ui.dart';

/// The current song and its lyrics, following the music.
class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.app});

  final AppController app;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  AppController get app => widget.app;

  /// The song whose timing is being corrected, if any.
  Song? _timing;

  Future<void> _edit() => _open(EditorPage.route(app));

  Future<void> _search() => _open(SearchPage.route(app));

  /// Shows a page that returns new lines for the current song.
  Future<void> _open(Route<List<LyricLine>> page) async {
    final song = app.current!;
    app.autoAdvance = false;
    final lines = await Navigator.push(context, page);
    app.autoAdvance = true;
    if (lines != null) await app.saveLyrics(song, lines);
  }

  Future<void> _delete() async {
    final song = app.current!;
    final sure = await confirmAction(
      context,
      title: 'Delete your saved lyrics?',
      detail:
          'Your edits and timing for "${song.title}" are lost. The app then '
          'looks the lyrics up again.',
      action: 'Delete',
    );
    if (sure) await app.deleteLyrics(song);
  }

  /// What a right click or long press on a line offers.
  Future<void> _lineMenu(int index, Offset where) async {
    // The moment the menu was asked for is when the line was heard.
    final heard = app.position.value.inMilliseconds;
    final song = app.current!;
    final before = app.lines;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final at = formatTime(heard);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        where & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        if (before[index].ms != null) ...[
          PopupMenuItem(value: 'one', child: Text('This line starts at $at')),
          PopupMenuItem(
            value: 'rest',
            child: Text('This and later lines start at $at'),
          ),
        ],
        const PopupMenuItem(
          value: 'edit',
          child: Text('Edit words and pronunciation'),
        ),
      ],
    );
    if (choice == null || !mounted || app.current?.path != song.path) return;

    final List<LyricLine> after;
    if (choice == 'edit') {
      final line = await askLine(context, before[index]);
      if (line == null) return;
      after = [...before]..[index] = line;
    } else if (choice == 'one') {
      after = retimed(before, index, heard);
    } else {
      after = shiftedFrom(before, index, heard);
    }
    if (!mounted || app.current?.path != song.path) return;
    await app.saveLyrics(song, after);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('Saved.'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => app.saveLyrics(song, before),
          ),
        ),
      );
  }

  Future<void> _move(List<LyricLine> Function(List<LyricLine>) change) =>
      app.saveLyrics(app.current!, change(app.lines));

  Widget _timingBar(ThemeData theme) {
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            const Text(
              'Press the button when you hear the first word sung. To fix one '
              'line, right-click or long-press it.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  onPressed: () => _move(
                    (l) => startingAt(l, app.position.value.inMilliseconds),
                  ),
                  child: const Text('First line starts now'),
                ),
                OutlinedButton(
                  onPressed: () => _move((l) => shifted(l, -500)),
                  child: const Text('0.5 s earlier'),
                ),
                OutlinedButton(
                  onPressed: () => _move((l) => shifted(l, 500)),
                  child: const Text('0.5 s later'),
                ),
                TextButton(
                  onPressed: () => setState(() => _timing = null),
                  child: const Text('Done'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Edit and options buttons for the current song's lyrics.
  List<Widget> _actions(Song song) => [
    IconButton(
      tooltip: 'Edit lyrics',
      onPressed: _edit,
      icon: const Icon(Icons.edit_note),
    ),
    PopupMenuButton<String>(
      tooltip: 'Lyrics options',
      onSelected: (choice) => switch (choice) {
        'timing' => setState(() => _timing = song),
        'search' => _search(),
        _ => _delete(),
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'search', child: Text('Search lyrics online')),
        if (isSynced(app.lines))
          const PopupMenuItem(value: 'timing', child: Text('Fix timing')),
        const PopupMenuItem(value: 'delete', child: Text('Delete saved lyrics')),
      ],
    ),
  ];

  Widget _cover(Song song, double size) {
    final art = app.artwork;
    final settings = app.settings;
    return SpinningCover(
      spinning: app.playing,
      cover: Cover(
        seed: song.title,
        size: size,
        shape: settings.coverShape,
        mascot: settings.mascot,
        image: art == null ? null : MemoryImage(art),
      ),
    );
  }

  /// Title and artist, centred under a big cover or left of a small one.
  Widget _names(Song song, ThemeData theme, {required bool big}) {
    final centred = big ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          song.title,
          maxLines: big ? 2 : 1,
          textAlign: centred,
          overflow: TextOverflow.ellipsis,
          style: (big ? theme.textTheme.headlineSmall : theme.textTheme.titleLarge)
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        Text(
          song.artist.isEmpty ? 'Unknown artist' : song.artist,
          maxLines: 1,
          textAlign: centred,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.settings]),
      builder: (context, _) {
        final song = app.current;
        if (song == null) {
          return const EmptyState(
            icon: Icons.lyrics,
            title: 'Nothing playing',
            detail: 'Choose a song to see its lyrics.',
          );
        }
        final theme = Theme.of(context);
        final layout = app.settings.layout;
        final timing = _timing?.path == song.path && isSynced(app.lines)
            ? _timingBar(theme)
            : null;
        return LayoutBuilder(
          builder: (context, box) {
            if (layout == NowPlaying.cover) {
              return _coverOnly(song, theme, box);
            }
            if (layout == NowPlaying.both && box.maxWidth >= 720) {
              final side = (box.maxWidth * 0.38).clamp(280.0, 380.0);
              final size = (side - 48).clamp(160.0, box.maxHeight - 170);
              return Row(
                children: [
                  SizedBox(
                    width: side,
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 16, 8, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _cover(song, size),
                            const SizedBox(height: 24),
                            _names(song, theme, big: true),
                            if (!app.loading)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: _actions(song),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: _body(theme)),
                        ?timing,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                  child: Row(
                    children: [
                      if (layout != NowPlaying.lyrics) ...[
                        _cover(song, 56),
                        const SizedBox(width: 14),
                      ],
                      Expanded(child: _names(song, theme, big: false)),
                      if (!app.loading) ..._actions(song),
                    ],
                  ),
                ),
                Expanded(child: _body(theme)),
                ?timing,
              ],
            );
          },
        );
      },
    );
  }

  Widget _coverOnly(Song song, ThemeData theme, BoxConstraints box) {
    final size = (box.maxWidth * 0.75).clamp(160.0, box.maxHeight - 150);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _cover(song, size.clamp(120.0, 520.0)),
            const SizedBox(height: 24),
            _names(song, theme, big: true),
            if (!app.loading)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: _actions(song),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(ThemeData theme) {
    if (app.loading) return const Center(child: CircularProgressIndicator());
    if (app.lines.isEmpty) {
      return EmptyState(
        icon: app.unreachable ? Icons.cloud_off : Icons.notes,
        title: app.unreachable
            ? 'Could not reach the lyrics service'
            : 'No lyrics found',
        detail: app.unreachable
            ? 'Check the connection and try again.'
            : 'Search under another name, or paste them in the editor.',
        action: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (app.unreachable)
              FilledButton.icon(
                onPressed: app.reloadLyrics,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            FilledButton.tonalIcon(
              onPressed: _search,
              icon: const Icon(Icons.search),
              label: const Text('Search online'),
            ),
            OutlinedButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.add),
              label: const Text('Add lyrics'),
            ),
          ],
        ),
      );
    }
    if (isSynced(app.lines) &&
        app.settings.lyricsStyle == LyricsStyle.threeLines) {
      return LineSlider(key: ObjectKey(app.lines), app: app, onMenu: _lineMenu);
    }
    // Without timing there is no current line, so show everything.
    return LyricsList(key: ObjectKey(app.lines), app: app, onMenu: _lineMenu);
  }
}
