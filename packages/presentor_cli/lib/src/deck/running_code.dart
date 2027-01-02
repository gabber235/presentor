import "dart:async";
import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The Dart files that an app runs, each with what stands for its text.
///
/// Flutter reads a file again only when its time is newer than the last time it
/// compiled. It goes on with the old text of a file that is gone, and of one that
/// an older file took the place of. [isFollowed] tells whether that can happen.
///
/// The app itself says which files these are. Every other way to list them
/// leaves out what nobody thought of, such as a file outside the packages.
class RunningCode {
  RunningCode._(this._digests, this._at);

  /// Asks the app of which the Dart VM listens at [service]. Flutter began to
  /// compile its code at [since] and is done by now.
  static Future<RunningCode> of(Uri service, {required DateTime since}) async {
    final at = DateTime.now();
    final paths = await _pathsAt(service).timeout(30.seconds);
    return RunningCode._({
      for (final path in paths)
        if (!_isInCache(path)) path: File(path)._digestBefore(since),
    }, at);
  }

  /// What stands for the text of each file, or null when it is not certain that
  /// Flutter read what is there.
  final Map<String, String?> _digests;

  /// When Flutter had read them all.
  final DateTime _at;

  /// Whether Flutter reads every file again that is not as the app has it.
  bool get isFollowed => _digests.entries.every((known) {
    final file = File(known.key);
    final stat = file.statSync();
    if (stat.type == FileSystemEntityType.notFound) return false;
    return stat.modified.isAfter(_at) || file._digest == known.value;
  });

  /// Whether pub downloaded the file at [path]. Nothing changes those, and
  /// Flutter never reads them again.
  static bool _isInCache(String path) =>
      path.contains(".pub-cache") || path.contains(r"Pub\Cache");

  static Future<Set<String>> _pathsAt(Uri service) async {
    final line = await WebSocket.connect("$service");
    final answers = StreamIterator(line);
    var asked = 0;
    Future<Map<Object?, Object?>> ask(
      String method, [
      Map<String, Object?> params = const {},
    ]) async {
      final id = "${++asked}";
      line.add(
        jsonEncode({
          ...{"jsonrpc": "2.0", "id": id},
          ...{"method": method, "params": params},
        }),
      );
      while (await answers.moveNext()) {
        switch (jsonDecode(answers.current as String)) {
          case {"id": final answered, "result": final Map<Object?, Object?> it}
              when answered == id:
            return it;
          case {"id": final answered, "error": final Object error}
              when answered == id:
            throw StateError("$error");
        }
      }
      throw StateError("The app ended.");
    }

    List<T> all<T>(Map<Object?, Object?> answer, String name) =>
        (answer[name]! as List).cast<T>();

    try {
      final paths = <String>{};
      for (final isolate in all<Map<Object?, Object?>>(
        await ask("getVM"),
        "isolates",
      )) {
        final ofIsolate = {"isolateId": isolate["id"]};
        final scripts = all<Map<Object?, Object?>>(
          await ask("getScripts", ofIsolate),
          "scripts",
        );
        final places = await ask("lookupResolvedPackageUris", {
          ...ofIsolate,
          "uris": [for (final script in scripts) script["uri"]],
        });
        paths.addAll([
          for (final place in all<String?>(places, "uris"))
            if (Uri.tryParse(place ?? "") case final uri?
                when uri.isScheme("file"))
              uri.toFilePath(),
        ]);
      }
      if (paths.isEmpty) throw StateError("The app names no files.");
      return paths;
    } finally {
      await line.close();
    }
  }
}

extension on File {
  String get _digest => "${sha1.convert(readAsBytesSync())}";

  /// What stands for its text when nobody touched it since [time], or null. An
  /// older file that takes its place does not change when it was written, and
  /// does change when it came there.
  String? _digestBefore(DateTime time) {
    final stat = statSync();
    if (stat.type == FileSystemEntityType.notFound) return null;
    if (stat.modified.isAfter(time) || stat.changed.isAfter(time)) return null;
    return _digest;
  }
}
