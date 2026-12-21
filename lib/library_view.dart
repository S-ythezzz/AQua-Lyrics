import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'collection.dart';
import 'controller.dart';
import 'settings.dart';
import 'shortcuts.dart';
import 'ui.dart';

/// Songs and playlists: search, sort, add, edit and remove, one or many.
class LibraryView extends StatefulWidget {
  const LibraryView({
    super.key,
    required this.app,
    required this.onAddFiles,
    required this.onAddFolder,
    this.searchFocus,
  });

  final AppController app;
  final VoidCallback onAddFiles;
  final VoidCallback onAddFolder;
  final FocusNode? searchFocus;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  final _search = TextEditingController();
  String? _playlistId;

  /// Paths of the ticked songs; null while not selecting.
  Set<String>? _selected;
  ModalRoute<Object?>? _route;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    _search.dispose();
    super.dispose();
  }

  Playlist? get _playlist => app.collection.playlist(_playlistId);
  List<Song> get _shown => app.collection.view(_playlist, _search.text);
  List<Song> get _ticked => [
    for (final s in app.collection.songs)
      if (_selected?.contains(s.path) ?? false) s,
  ];

  /// Select all, remove and cancel, only while selecting.
  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        _selected == null ||
        _route?.isCurrent != true ||
        isTyping()) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final control =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _selected = null);
    } else if (key == LogicalKeyboardKey.delete) {
      _removeTicked();
    } else if (control && key == LogicalKeyboardKey.keyA) {
      _selectAll();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _selectAll() =>
      setState(() => _selected = {for (final s in _shown) s.path});

  void _toggle(Song song) => setState(() {
    final selected = _selected ??= {};
    if (!selected.remove(song.path)) selected.add(song.path);
  });

  Future<Playlist?> _newPlaylist() async {
    final name = await askFields(
      context,
      title: 'New playlist',
      fields: [(label: 'Name', value: '')],
      confirm: 'Create',
    );
    if (name == null || name.first.trim().isEmpty) return null;
    return app.createPlaylist(name.first);
  }

  Future<void> _rename(Playlist p) async {
    final name = await askFields(
      context,
      title: 'Rename playlist',
      fields: [(label: 'Name', value: p.name)],
    );
    if (name != null) await app.renamePlaylist(p, name.first);
  }

  Future<void> _delete(Playlist p) async {
    final sure = await confirmAction(
      context,
      title: 'Delete "${p.name}"?',
      detail: 'The songs stay in your library.',
      action: 'Delete',
    );
    if (sure) await app.deletePlaylist(p);
  }

  Future<void> _editSong(Song song) async {
    final values = await askFields(
      context,
      title: 'Song details',
      fields: [
        (label: 'Title', value: song.title),
        (label: 'Artist', value: song.artist),
      ],
    );
    if (values != null) await app.editSong(song, values[0], values[1]);
  }

  /// Asks first. True once the songs are gone.
  Future<bool> _remove(List<Song> songs) async {
    if (songs.isEmpty) return false;
    final many = songs.length > 1;
    final sure = await confirmAction(
      context,
      title: many
          ? 'Remove ${songs.length} songs?'
          : 'Remove "${songs.first.title}"?',
      detail: many
          ? 'They leave your library and playlists. The audio files stay on '
                'this device.'
          : 'It leaves your library and playlists. The audio file stays on '
                'this device.',
      action: 'Remove',
    );
    if (sure) await app.removeSongs(songs);
    return sure;
  }

  Future<void> _removeTicked() async {
    final removed = await _remove(_ticked);
    if (removed && mounted) setState(() => _selected = null);
  }

  Future<void> _choosePlaylist(List<Song> songs) async {
    // An empty id stands for "make a new one".
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add to playlist'),
        children: [
          for (final p in app.collection.playlists)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, p.id),
              child: Text(p.name),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('+ New playlist'),
          ),
        ],
      ),
    );
    if (id == null || !mounted) return;
    final p = id.isEmpty ? await _newPlaylist() : app.collection.playlist(id);
    if (p != null) await app.addAllToPlaylist(p, songs);
  }

  Widget _sortButton() {
    final current = app.collection.sort;
    return MenuAnchor(
      menuChildren: [
        for (final sort in SortBy.values)
          MenuItemButton(
            leadingIcon: Icon(sort == current ? Icons.check : null),
            onPressed: () => app.sortBy(sort),
            child: Text(sort.label),
          ),
        const Divider(),
        MenuItemButton(
          leadingIcon: Icon(app.collection.reversed ? Icons.check : null),
          onPressed: () =>
              app.sortBy(current, reversed: !app.collection.reversed),
          child: const Text('Reverse order'),
        ),
      ],
      builder: (context, menu, _) => IconButton(
        tooltip: 'Sort songs',
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.sort),
      ),
    );
  }

  Widget _addButton() => MenuAnchor(
    menuChildren: [
      MenuItemButton(
        leadingIcon: const Icon(Icons.audio_file_outlined),
        onPressed: widget.onAddFiles,
        child: const Text('Choose files'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.folder_outlined),
        onPressed: widget.onAddFolder,
        child: const Text('Add a whole folder'),
      ),
    ],
    builder: (context, menu, _) => IconButton.filledTonal(
      tooltip: 'Add songs',
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      icon: const Icon(Icons.add),
    ),
  );

  Widget _selectionBar(Playlist? playlist) {
    final ticked = _ticked;
    final any = ticked.isNotEmpty;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Stop selecting',
            onPressed: () => setState(() => _selected = null),
            icon: const Icon(Icons.close),
          ),
          Expanded(child: Text('${ticked.length} selected')),
          IconButton(
            tooltip: 'Select all',
            onPressed: _selectAll,
            icon: const Icon(Icons.select_all),
          ),
          IconButton(
            tooltip: 'Add selected to playlist',
            onPressed: any ? () => _choosePlaylist(ticked) : null,
            icon: const Icon(Icons.playlist_add),
          ),
          if (playlist != null)
            IconButton(
              tooltip: 'Remove selected from this playlist',
              onPressed: any
                  ? () {
                      app.removeAllFromPlaylist(playlist, ticked);
                      setState(() => _selected = null);
                    }
                  : null,
              icon: const Icon(Icons.playlist_remove),
            ),
          IconButton(
            tooltip: 'Remove selected from library',
            onPressed: any ? _removeTicked : null,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final playlist = _playlist;
        final songs = _shown;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Image.asset(
                      'assets/icon.png',
                      width: 38,
                      height: 38,
                      cacheWidth: 96,
                      errorBuilder: (_, _, _) => const SizedBox(width: 38),
                    ),
                  ),
                  Expanded(
                    // Shrinks on a narrow screen instead of being cut off.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AQua Lyrics',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'A Quality Lyrics Player',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  _sortButton(),
                  IconButton(
                    tooltip: 'Select songs',
                    onPressed: () => setState(
                      () => _selected = _selected == null ? {} : null,
                    ),
                    icon: const Icon(Icons.checklist),
                  ),
                  _addButton(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _search,
                focusNode: widget.searchFocus,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search title or artist',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                children: [
                  ChoiceChip(
                    label: const Text('All songs'),
                    selected: playlist == null,
                    onSelected: (_) => setState(() => _playlistId = null),
                  ),
                  for (final p in app.collection.playlists)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(p.name),
                        selected: p == playlist,
                        onSelected: (_) => setState(() => _playlistId = p.id),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.playlist_add),
                      label: const Text('New playlist'),
                      onPressed: () async {
                        final created = await _newPlaylist();
                        if (created != null && mounted) {
                          setState(() => _playlistId = created.id);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (_selected != null)
              _selectionBar(playlist)
            else if (playlist != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        songs.length == 1 ? '1 song' : '${songs.length} songs',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Rename playlist',
                      onPressed: () => _rename(playlist),
                      icon: const Icon(Icons.drive_file_rename_outline),
                    ),
                    IconButton(
                      tooltip: 'Delete playlist',
                      onPressed: () => _delete(playlist),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ),
            Expanded(child: _list(songs, playlist)),
          ],
        );
      },
    );
  }

  /// The song's picture in the list, marked while it is the one playing.
  Widget _rowCover(Song song, bool current, double size) {
    final shape = app.settings.coverShape;
    final cover = Cover(
      seed: song.title,
      size: size,
      shape: shape == CoverShape.vinyl ? CoverShape.rounded : shape,
      mascot: app.settings.mascot,
    );
    if (!current) return cover;
    return Stack(
      alignment: Alignment.center,
      children: [
        cover,
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(
              shape == CoverShape.square ? size * 0.03 : size * 0.22,
            ),
          ),
          child: Icon(
            app.playing ? Icons.equalizer_rounded : Icons.pause_rounded,
            color: Colors.white,
            size: size * 0.55,
          ),
        ),
      ],
    );
  }

  Widget _list(List<Song> songs, Playlist? playlist) {
    if (songs.isEmpty) {
      if (_search.text.isNotEmpty) {
        return const EmptyState(
          icon: Icons.search_off,
          title: 'No matching songs',
        );
      }
      return playlist == null
          ? const EmptyState(
              icon: Icons.library_music,
              title: 'Your library is empty',
              detail: 'Use "Add songs" to choose files or a folder.',
            )
          : const EmptyState(
              icon: Icons.queue_music,
              title: 'This playlist is empty',
              detail: 'Open a song\'s menu and choose "Add to playlist".',
            );
    }
    final colors = Theme.of(context).colorScheme;
    final settings = app.settings;
    final small = settings.compact;
    // Playing from a search plays on through the whole list, not just what
    // the search found.
    final queue = _search.text.isEmpty ? songs : app.collection.view(playlist);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      itemCount: songs.length,
      itemBuilder: (context, i) {
        final song = songs[i];
        final playing = app.current?.path == song.path;
        final selecting = _selected != null;
        final ticked = _selected?.contains(song.path) ?? false;
        final length = song.duration;
        return ListTile(
          key: ValueKey(song.path),
          dense: small,
          visualDensity: small ? VisualDensity.compact : null,
          selected: playing || ticked,
          selectedTileColor: colors.secondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: selecting
              ? SizedBox(
                  width: 44,
                  child: Checkbox(
                    value: ticked,
                    onChanged: (_) => _toggle(song),
                  ),
                )
              : _rowCover(song, playing, small ? 34 : 44),
          title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [
              song.artist.isEmpty ? 'Unknown artist' : song.artist,
              if (length != null) clock(length),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => selecting ? _toggle(song) : app.play(song, queue),
          onLongPress: () => _toggle(song),
          trailing: selecting
              ? null
              : PopupMenuButton<String>(
                  tooltip: 'Song options',
                  onSelected: (choice) => switch (choice) {
                    'edit' => _editSong(song),
                    'playlist' => _choosePlaylist([song]),
                    'unlist' => app.removeFromPlaylist(playlist!, song),
                    'select' => _toggle(song),
                    _ => _remove([song]),
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit details'),
                    ),
                    const PopupMenuItem(
                      value: 'playlist',
                      child: Text('Add to playlist'),
                    ),
                    if (playlist != null)
                      const PopupMenuItem(
                        value: 'unlist',
                        child: Text('Remove from this playlist'),
                      ),
                    const PopupMenuItem(value: 'select', child: Text('Select')),
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from library'),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
