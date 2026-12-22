import "dart:async";
import "dart:io";
import "dart:typed_data";

import "package:flutter_secure_storage/flutter_secure_storage.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";

/// The Freesound transport of a desktop: the key of the environment's
/// `FREESOUND_API_KEY`, HTTPS without redirects and files in the system's
/// temporary folder.
const FreesoundTransport platformFreesound = _IoFreesound();

class _IoFreesound implements FreesoundTransport, FreesoundKeyStore {
  const _IoFreesound();

  static const _storage = FlutterSecureStorage(
    mOptions: MacOsOptions(
      accountName: "com.presentor.launcher.freesound",
      label: "Presentor Freesound API key",
      usesDataProtectionKeychain: false,
      synchronizable: false,
    ),
  );
  static const _entry = "com.presentor.launcher.freesound.apiKey";

  @override
  Future<String?> readKey() => _storage.read(key: _entry);

  @override
  Future<void> saveKey(String value) =>
      _storage.write(key: _entry, value: value);

  @override
  Future<void> removeKey() => _storage.delete(key: _entry);

  static const _folder = "presentor_freesound";

  @override
  String? get apiKey {
    final key = Platform.environment["FREESOUND_API_KEY"]?.trim();
    return key == null || key.isEmpty ? null : key;
  }

  /// One client for every request, so the next one uses the connection of the
  /// last instead of making its own.
  static final _client = HttpClient()
    ..connectionTimeout = 10.seconds
    ..idleTimeout = 1.minutes;

  Future<HttpClientResponse> _ask(
    Uri uri,
    Map<String, String> headers, {
    int expected = HttpStatus.ok,
  }) async {
    if (uri.scheme != "https") {
      throw const FreesoundFailure("Freesound is asked over HTTPS only");
    }
    final request = await _client.getUrl(uri)
      ..followRedirects = false;
    headers.forEach(request.headers.set);
    final response = await request.close().timeout(20.seconds);
    if (response.statusCode != expected) {
      unawaited(response.listen(null).cancel());
      throw FreesoundFailure(
        response.statusCode == HttpStatus.unauthorized
            ? "Freesound refused the API key"
            : response.statusCode == HttpStatus.tooManyRequests
            ? "Too many searches at once. Wait a minute and try again"
            : "Freesound answered ${response.statusCode}",
      );
    }
    return response;
  }

  static Stream<Uint8List> _bytes(
    HttpClientResponse response,
    int maxBytes,
  ) async* {
    var size = 0;
    await for (final chunk in response.timeout(20.seconds)) {
      size += chunk.length;
      if (size > maxBytes) {
        throw const FreesoundFailure("Freesound sent more than expected");
      }
      yield chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    }
  }

  @override
  Future<Uint8List> get(
    Uri uri, {
    required int maxBytes,
    Map<String, String> headers = const {},
  }) async {
    final body = BytesBuilder(copy: false);
    await _bytes(await _ask(uri, headers), maxBytes).forEach(body.add);
    return body.takeBytes();
  }

  @override
  Future<({int? size, Stream<Uint8List> bytes})> open(
    Uri uri, {
    required int maxBytes,
    int from = 0,
  }) async {
    final response = await _ask(uri, {
      if (from > 0) HttpHeaders.rangeHeader: "bytes=$from-",
    }, expected: from > 0 ? HttpStatus.partialContent : HttpStatus.ok);
    final left = response.contentLength;
    return (
      size: left < 0 ? null : from + left,
      bytes: _bytes(response, maxBytes),
    );
  }

  @override
  Future<String> writeTemp(String name, List<int> bytes) async {
    final folder = await Directory.systemTemp.createTemp(_folder);
    try {
      final file = File(p.join(folder.path, p.basename(name)));
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } on Object {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  @override
  Future<void> discard(String path) async {
    final folder = File(path).parent;
    if (!p.basename(folder.path).startsWith(_folder)) return;
    if (folder.existsSync()) await folder.delete(recursive: true);
  }
}
