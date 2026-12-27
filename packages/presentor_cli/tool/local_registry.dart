import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:yaml/yaml.dart";

/// A package server on this computer that has the packages of this
/// repository as `dart pub publish` would upload them, and sends pub to
/// pub.dev for every other one. With it a computer installs Presentor as a
/// person does, before anything is published.
class LocalRegistry {
  LocalRegistry._(this._server, this._archives, this._pubspecs) {
    _server.listen(_answer);
  }

  /// Packs the packages in [packages], folders by their name, into
  /// [archives] and starts to serve them.
  static Future<LocalRegistry> start(
    Map<String, String> packages, {
    required Directory archives,
  }) async {
    for (final MapEntry(key: name, value: folder) in packages.entries) {
      final packed = await Process.run(Platform.resolvedExecutable, [
        ...["pub", "publish", "--to-archive"],
        p.join(archives.path, "$name.tar.gz"),
      ], workingDirectory: folder);
      if (packed.exitCode == 0) continue;
      throw StateError("Cannot pack $name:\n${packed.stdout}${packed.stderr}");
    }
    return LocalRegistry._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      archives,
      {
        for (final MapEntry(key: name, value: folder) in packages.entries)
          name: loadYaml(
            File(p.join(folder, "pubspec.yaml")).readAsStringSync(),
          ),
      },
    );
  }

  final HttpServer _server;
  final Directory _archives;
  final Map<String, Object?> _pubspecs;

  /// Where it is, for `PUB_HOSTED_URL`.
  String get url => "http://localhost:${_server.port}";

  /// Stops serving.
  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.pathSegments;
    switch (path) {
      case ["api", "packages", final name] when _pubspecs.containsKey(name):
        final pubspec = _pubspecs[name]! as Map;
        final version = {
          "version": pubspec["version"],
          "archive_url": "$url/archives/$name.tar.gz",
          "pubspec": pubspec,
        };
        response.headers.contentType = ContentType.json;
        response.write(
          jsonEncode({
            "name": name,
            "latest": version,
            "versions": [version],
          }),
        );
      case ["archives", final name]:
        await response.addStream(File(p.join(_archives.path, name)).openRead());
      default:
        await response.redirect(
          Uri.https("pub.dev", request.uri.path, request.uri.queryParameters),
        );
        return;
    }
    await response.close();
  }
}
