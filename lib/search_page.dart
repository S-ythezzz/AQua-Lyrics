import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'lrclib.dart';
import 'lyrics.dart';
import 'search.dart';
import 'ui.dart';

/// Lets the user find the lyrics when the app could not, or picked wrong.
/// Returns the chosen lines.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.app});

  final AppController app;

  static Route<List<LyricLine>> route(AppController app) =>
      MaterialPageRoute(builder: (_) => SearchPage(app: app));

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _song = widget.app.current!;
  late final _names = searchNames(_song.title, _song.artist);
  final _query = TextEditingController();
  late Future<List<LyricsChoice>> _results;

  /// Lines fetched for results the search gave no preview of.
  final _fetched = <LyricsChoice, Future<List<LyricLine>>>{};
  bool _all = false;

  @override
  void initState() {
    super.initState();
    _query.text = '${_names.artist} ${_names.title}'.trim();
    _results = _find();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<List<LyricsChoice>> _find() {
    final query = _query.text.trim();
    final found = widget.app.lyrics
        .search(query)
        .then((all) => tidy(all, query: query, length: _song.duration));
    // The screen shows the error, and may start listening a moment later.
    found.ignore();
    return found;
  }

  void _search([String? query]) => setState(() {
    if (query != null) _query.text = query;
    _all = false;
    _fetched.clear();
    _results = _find();
  });

  Future<List<LyricLine>> _lines(LyricsChoice c) =>
      _fetched[c] ??= (c.preview != null ? Future.value(c.preview!) : c.fetch())
          .catchError((Object e) {
            debugPrint('Lyrics failed: $e');
            return <LyricLine>[];
          });

  Future<void> _open(LyricsChoice choice) async {
    final picked = await showDialog<List<LyricLine>>(
      context: context,
      builder: (context) =>
          _Preview(app: widget.app, choice: choice, lines: _lines(choice)),
    );
    if (picked == null || !mounted) return;
    if (widget.app.lines.isNotEmpty) {
      final sure = await confirmAction(
        context,
        title: 'Replace the current lyrics?',
        detail: 'Your edits and timing for "${_song.title}" are replaced.',
        action: 'Replace',
      );
      if (!sure || !mounted) return;
    }
    Navigator.pop(context, picked);
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = {
      'Artist + title': '${_names.artist} ${_names.title}'.trim(),
      if (_names.artist.isNotEmpty) 'Title only': _names.title,
      if (_names.artist.isNotEmpty) 'Artist only': _names.artist,
    };
    return Scaffold(
      appBar: AppBar(title: Text('Lyrics for ${_song.title}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    labelText: 'Artist and title, in any language',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Search',
                      onPressed: _search,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final MapEntry(:key, :value) in shortcuts.entries)
                      ActionChip(
                        label: Text(key),
                        onPressed: () => _search(value),
                      ),
                  ],
                ),
              ),
              Expanded(child: _list()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list() {
    return FutureBuilder(
      future: _results,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return EmptyState(
            icon: Icons.cloud_off,
            title: 'Could not reach the lyrics services',
            detail: 'Check the connection and search again.',
            action: FilledButton(
              onPressed: _search,
              child: const Text('Try again'),
            ),
          );
        }
        final choices = snapshot.data!;
        if (choices.isEmpty) {
          return const EmptyState(
            icon: Icons.search_off,
            title: 'Nothing found',
            detail:
                'Try the artist only, or the title in its original writing. '
                'You can also paste the lyrics in the editor.',
          );
        }
        // Only the likely ones at first; the rest are a tap away.
        final best = [
          for (final c in choices)
            if (likely(c, query: _query.text, length: _song.duration)) c,
        ];
        final first = (best.isEmpty ? choices : best).take(6).toList();
        final shown = _all ? choices : first;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final c in shown) _card(c),
            if (shown.length < choices.length)
              TextButton(
                onPressed: () => setState(() => _all = true),
                child: Text(
                  'Show ${choices.length - shown.length} other results',
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _card(LyricsChoice c) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fits = lengthGap(c, _song.duration) <= 3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(c),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: FutureBuilder(
              future: _lines(c),
              initialData: c.preview,
              builder: (context, snapshot) {
                final lines = snapshot.data;
                final sample = [
                  for (final l in lines ?? const <LyricLine>[])
                    if (l.text.isNotEmpty) l.text,
                ].take(2).join('\n');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.title, style: theme.textTheme.titleMedium),
                    Text(
                      [
                        c.artist,
                        if (c.duration != null) clock(c.duration!),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (fits)
                          _badge('Same length', colors.primaryContainer),
                        if (lines != null && isSynced(lines))
                          _badge('Timed', colors.secondaryContainer),
                        if (lines != null && lines.isNotEmpty)
                          _badge(scriptOf(lines)!, colors.secondaryContainer),
                        if (c.copies > 1)
                          _badge(
                            '${c.copies} uploads',
                            colors.surfaceContainerHighest,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      lines == null
                          ? 'Loading preview…'
                          : (sample.isEmpty ? 'No words in this one.' : sample),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall),
    ),
  );
}

/// The whole of one result, to read before using it.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.app,
    required this.choice,
    required this.lines,
  });

  final AppController app;
  final LyricsChoice choice;
  final Future<List<LyricLine>> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder(
      future: lines,
      builder: (context, snapshot) {
        final found = snapshot.data;
        final roman = app.romanizeText([
          for (final l in found ?? const <LyricLine>[]) l.text,
        ]);
        return AlertDialog(
          title: Text(choice.title),
          content: SizedBox(
            width: 520,
            height: 460,
            child: found == null
                ? const Center(child: CircularProgressIndicator())
                : found.isEmpty
                ? const Center(child: Text('This one has no lyrics.'))
                : ListView.builder(
                    itemCount: found.length,
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(found[i].text),
                          if (roman[i] != null && found[i].text.isNotEmpty)
                            Text(
                              roman[i]!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: found == null || found.isEmpty
                  ? null
                  : () => Navigator.pop(context, found),
              child: const Text('Use these lyrics'),
            ),
          ],
        );
      },
    );
  }
}
