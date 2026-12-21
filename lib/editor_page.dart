import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'line_dialog.dart';
import 'lyrics.dart';
import 'ui.dart';

/// Add, edit, delete and time lyric lines. Pops with the new lines on save.
class EditorPage extends StatefulWidget {
  const EditorPage({super.key, required this.app});

  final AppController app;

  static Route<List<LyricLine>> route(AppController app) =>
      MaterialPageRoute(builder: (_) => EditorPage(app: app));

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  // Copies, so leaving without saving changes nothing.
  late List<LyricLine> _lines = [
    for (final l in widget.app.lines) LyricLine.fromJson(l.toJson()),
  ];
  late final String _original;
  late List<String?> _auto = _romanize();
  int _next = 0;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    _original = _encode();
  }

  String _encode() => jsonEncode([for (final l in _lines) l.toJson()]);
  bool get _changed => _encode() != _original;
  List<String?> _romanize() =>
      app.romanizeText([for (final l in _lines) l.text]);

  void _change(VoidCallback edit) => setState(() {
    edit();
    _auto = _romanize();
    if (_next > _lines.length) _next = _lines.length;
  });

  /// Adds a line at [index], or edits the one there when [existing].
  Future<void> _editLine(int index, {bool existing = true}) async {
    final updated = await askLine(
      context,
      existing ? _lines[index] : LyricLine(''),
      title: existing ? 'Edit line' : 'New line',
    );
    if (updated == null) return;
    _change(() {
      if (existing) {
        _lines[index] = updated;
      } else {
        _lines.insert(index, updated);
      }
    });
  }

  void _deleteLine(int index) {
    final removed = _lines[index];
    _change(() {
      _lines.removeAt(index);
      if (index < _next) _next--;
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('Line deleted.'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (mounted) {
                _change(
                  () => _lines.insert(index.clamp(0, _lines.length), removed),
                );
              }
            },
          ),
        ),
      );
  }

  Future<void> _paste() async {
    final values = await askFields(
      context,
      title: 'Paste lyrics',
      fields: [(label: 'Plain text or LRC', value: '')],
      confirm: 'Replace lyrics',
      maxLines: 12,
    );
    if (values == null || values.first.trim().isEmpty) return;
    _change(() {
      _lines = parseLyrics(values.first);
      _next = 0;
    });
  }

  Future<void> _leave() async {
    final sure = await confirmAction(
      context,
      title: 'Discard your changes?',
      detail: 'The edits on this screen are not saved yet.',
      action: 'Discard',
    );
    if (sure && mounted) Navigator.pop(context);
  }

  void _save() {
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.pop(context, _lines);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(app.current?.title ?? 'Edit lyrics'),
          actions: [
            IconButton(
              tooltip: 'Paste lyrics',
              onPressed: _paste,
              icon: const Icon(Icons.content_paste),
            ),
            IconButton(
              tooltip: 'Add line',
              onPressed: () => _editLine(_lines.length, existing: false),
              icon: const Icon(Icons.add),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton(onPressed: _save, child: const Text('Save')),
            ),
          ],
        ),
        body: _lines.isEmpty ? _empty() : _list(),
        bottomNavigationBar: _lines.isEmpty ? null : _syncBar(),
      ),
    );
  }

  Widget _empty() => EmptyState(
    icon: Icons.notes,
    title: 'No lines yet',
    detail: 'Paste the whole song, or add one line at a time.',
    action: FilledButton.icon(
      onPressed: _paste,
      icon: const Icon(Icons.content_paste),
      label: const Text('Paste lyrics'),
    ),
  );

  Widget _list() {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _lines.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final line = _lines[i];
            final roman = line.roman ?? _auto[i];
            return Card(
              color: i == _next ? theme.colorScheme.secondaryContainer : null,
              child: ListTile(
                leading: SizedBox(
                  width: 64,
                  child: Text(
                    line.ms == null ? '--:--' : formatTime(line.ms),
                    style: theme.textTheme.labelMedium,
                  ),
                ),
                title: Text(line.text),
                subtitle: roman == null ? null : Text(roman),
                onTap: () => _editLine(i),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Line options',
                  onSelected: (choice) => switch (choice) {
                    'above' => _editLine(i, existing: false),
                    'below' => _editLine(i + 1, existing: false),
                    'sync' => setState(() => _next = i),
                    'untime' => _change(() => line.ms = null),
                    _ => _deleteLine(i),
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'above', child: Text('Insert above')),
                    PopupMenuItem(value: 'below', child: Text('Insert below')),
                    PopupMenuItem(value: 'sync', child: Text('Sync from here')),
                    PopupMenuItem(value: 'untime', child: Text('Clear time')),
                    PopupMenuItem(value: 'delete', child: Text('Delete line')),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _syncBar() => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Restart sync',
            onPressed: () {
              app.engine.seek(Duration.zero);
              setState(() => _next = 0);
            },
            icon: const Icon(Icons.restart_alt),
          ),
          IconButton(
            tooltip: 'Play or pause',
            onPressed: app.engine.playOrPause,
            icon: const Icon(Icons.play_circle),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: FilledButton.icon(
              onPressed: _next < _lines.length
                  ? () => _change(() {
                      _lines[_next].ms = app.engine.position.inMilliseconds;
                      _next++;
                    })
                  : null,
              icon: const Icon(Icons.timer),
              label: Text(
                _next < _lines.length
                    ? 'Sync line ${_next + 1} of ${_lines.length}'
                    : 'All lines synced',
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
