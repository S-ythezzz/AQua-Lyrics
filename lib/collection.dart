import 'dart:convert';
import 'dart:io';

class Song {
  Song(this.path, {required this.title, this.artist = '', this.duration});

  final String path;
  String title;
  String artist;
  Duration? duration;

  String get fileName => path.split(RegExp(r'[/\\]')).last;

  Map<String, dynamic> toJson() => {
    'path': path,
    'title': title,
    'artist': artist,
    'ms': duration?.inMilliseconds,
  };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
    j['path'] as String,
    title: j['title'] as String,
    artist: j['artist'] as String? ?? '',
    duration: j['ms'] == null ? null : Duration(milliseconds: j['ms'] as int),
  );
}

class Playlist {
  Playlist(this.id, this.name, [List<String>? paths]) : paths = paths ?? [];

  final String id;
  String name;
  final List<String> paths;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'paths': paths};

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
    j['id'] as String,
    j['name'] as String,
    (j['paths'] as List).cast<String>(),
  );
}

enum SortBy {
  added('Date added'),
  title('Title'),
  artist('Artist'),
  length('Length');

  const SortBy(this.label);

  final String label;
}

/// Songs and playlists. Removing anything here never deletes an audio file.
class Collection {
  Collection({
    List<Song>? songs,
    List<Playlist>? playlists,
    this.sort = SortBy.added,
    this.reversed = false,
  }) : songs = songs ?? [],
       playlists = playlists ?? [];

  /// The order [view] lists songs in.
  SortBy sort;
  bool reversed;

  final List<Song> songs;
  final List<Playlist> playlists;

  /// Adds the songs not already in the library and returns them.
  List<Song> add(Iterable<Song> incoming) {
    final known = {for (final s in songs) s.path};
    final added = [
      for (final s in incoming)
        if (known.add(s.path)) s,
    ];
    songs.addAll(added);
    return added;
  }

  void edit(Song song, {required String title, required String artist}) {
    if (title.trim().isNotEmpty) song.title = title.trim();
    song.artist = artist.trim();
  }

  void remove(Song song) {
    songs.removeWhere((s) => s.path == song.path);
    for (final p in playlists) {
      p.paths.remove(song.path);
    }
  }

  Playlist? playlist(String? id) {
    for (final p in playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  Playlist createPlaylist(String name) {
    var id = DateTime.now().microsecondsSinceEpoch;
    while (playlist('$id') != null) {
      id++;
    }
    final created = Playlist('$id', name.trim());
    playlists.add(created);
    return created;
  }

  void deletePlaylist(Playlist p) => playlists.remove(p);

  void addToPlaylist(Playlist p, Song song) {
    if (!p.paths.contains(song.path)) p.paths.add(song.path);
  }

  /// The songs of a playlist, or the whole library when [p] is null, filtered
  /// by title or artist and sorted.
  List<Song> view(Playlist? p, [String query = '']) {
    var list = songs;
    if (p != null) {
      final byPath = {for (final s in songs) s.path: s};
      list = [for (final path in p.paths) ?byPath[path]];
    }
    final q = query.trim().toLowerCase();
    final found = [
      for (final s in list)
        if (q.isEmpty ||
            s.title.toLowerCase().contains(q) ||
            s.artist.toLowerCase().contains(q))
          s,
    ];
    final ordered = sort == SortBy.added ? found : _sorted(found);
    return reversed ? ordered.reversed.toList() : ordered;
  }

  List<Song> _sorted(List<Song> songs) {
    int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    int compare(Song a, Song b) {
      final first = switch (sort) {
        SortBy.artist => text(a.artist, b.artist),
        SortBy.length => (a.duration ?? Duration.zero).compareTo(
          b.duration ?? Duration.zero,
        ),
        _ => 0,
      };
      return first != 0 ? first : text(a.title, b.title);
    }

    return [...songs]..sort(compare);
  }

  Map<String, dynamic> toJson() => {
    'sort': sort.name,
    'reversed': reversed,
    'songs': [for (final s in songs) s.toJson()],
    'playlists': [for (final p in playlists) p.toJson()],
  };

  factory Collection.fromJson(Map<String, dynamic> j) => Collection(
    sort: SortBy.values.asNameMap()[j['sort']] ?? SortBy.added,
    reversed: j['reversed'] as bool? ?? false,
    songs: [
      for (final s in j['songs'] as List)
        Song.fromJson(s as Map<String, dynamic>),
    ],
    playlists: [
      for (final p in j['playlists'] as List)
        Playlist.fromJson(p as Map<String, dynamic>),
    ],
  );

  static File _file(Directory dir) => File('${dir.path}/library.json');

  static Future<Collection> load(Directory dir) async {
    final file = _file(dir);
    if (!await file.exists()) return Collection();
    try {
      final data = jsonDecode(await file.readAsString());
      return Collection.fromJson(data as Map<String, dynamic>);
    } catch (_) {
      // Keep the unreadable file so the next save cannot destroy it.
      await file.rename('${file.path}.broken');
      return Collection();
    }
  }

  Future<void> save(Directory dir) async {
    final text = jsonEncode(toJson());
    await dir.create(recursive: true);
    // Write aside first: a crash must not leave half a library.
    final draft = File('${_file(dir).path}.tmp');
    await draft.writeAsString(text, flush: true);
    await draft.rename(_file(dir).path);
  }
}
