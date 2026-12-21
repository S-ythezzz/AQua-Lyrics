import 'dart:io';

import 'package:auto_lyrics_player/old_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root, old, data;

  setUp(() {
    root = Directory.systemTemp.createTempSync('aqua');
    old = Directory('${root.path}/auto_lyrics_player');
    data = Directory('${root.path}/AQua Lyrics');
    File('${old.path}/lyrics/a song.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('words');
    File('${old.path}/library.json').writeAsStringSync('old');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('brings the library and saved lyrics to the new name', () async {
    await adoptOldData(data);
    expect(File('${data.path}/library.json').readAsStringSync(), 'old');
    expect(File('${data.path}/lyrics/a song.json').readAsStringSync(), 'words');
    expect(File('${old.path}/library.json').existsSync(), isTrue);
  });

  test('never replaces a library already under the new name', () async {
    File('${data.path}/library.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('new');
    await adoptOldData(data);
    expect(File('${data.path}/library.json').readAsStringSync(), 'new');
    expect(Directory('${data.path}/lyrics').existsSync(), isFalse);
  });
}
