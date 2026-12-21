import 'dart:io';

/// The app was first named auto_lyrics_player, and kept the library and saved
/// lyrics in a folder of that name. Copies them into [data] on the first start
/// under the new name. The old folder is left as it was.
Future<void> adoptOldData(Directory data) async {
  final old = '${data.parent.path}/auto_lyrics_player';
  final library = File('$old/library.json');
  if (await File('${data.path}/library.json').exists() ||
      !await library.exists()) {
    return;
  }
  await Directory('${data.path}/lyrics').create(recursive: true);
  final lyrics = Directory('$old/lyrics');
  if (await lyrics.exists()) {
    await for (final file in lyrics.list()) {
      if (file is File) {
        await file.copy('${data.path}/lyrics/${file.uri.pathSegments.last}');
      }
    }
  }
  // Last, so a copy that was cut short starts again.
  await library.copy('${data.path}/library.json');
}
