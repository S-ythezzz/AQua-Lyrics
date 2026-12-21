import 'dart:convert';
import 'dart:io';

/// A lyrics service could not be reached, which is not the same as it having
/// nothing for the song.
class Unreachable implements Exception {
  Unreachable(this.host);

  final String host;

  @override
  String toString() => 'Could not reach $host';
}

/// Reads JSON from [uri], trying once more after a passing failure. Returns
/// null if the service has nothing there.
Future<Object?> getJson(Uri uri) async {
  for (var attempt = 1; ; attempt++) {
    final client = HttpClient()
      ..userAgent = 'AQuaLyrics/0.1'
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await () async {
        final request = await client.getUrl(uri);
        final response = await request.close();
        if (response.statusCode == 429 || response.statusCode >= 500) {
          throw const HttpException('busy');
        }
        if (response.statusCode != 200) return null;
        return jsonDecode(await response.transform(utf8.decoder).join());
      }().timeout(const Duration(seconds: 15));
    } on Exception {
      if (attempt == 2) throw Unreachable(uri.host);
      await Future<void>.delayed(const Duration(seconds: 1));
    } finally {
      client.close(force: true);
    }
  }
}
