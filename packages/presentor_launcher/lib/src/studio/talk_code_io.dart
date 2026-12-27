import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_launcher/src/studio/talk_code.dart";

/// The Dart files under the `lib` folder of a talk.
class TalkCodeFiles implements TalkCode {
  /// The code of the talk in [folder].
  const TalkCodeFiles(this.folder);

  /// The talk's folder.
  final String folder;

  @override
  Future<CodeLine?> lineNaming(String name) {
    final folder = this.folder;
    return Isolate.run(() => _lineNaming(folder, name));
  }

  static CodeLine? _lineNaming(String folder, String name) {
    final code = Directory(p.join(folder, "lib"));
    if (!code.existsSync()) return null;
    final files =
        code
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith(".dart"))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    CodeLine? named;
    for (final file in files) {
      for (final (index, text) in file.readAsLinesSync().indexed) {
        if (!text.contains('"$name"') && !text.contains("'$name'")) continue;
        final line = CodeLine(
          p.posix.joinAll(p.split(p.relative(file.path, from: folder))),
          index + 1,
        );
        if (text.contains("SoundTrack(")) return line;
        named ??= line;
      }
    }
    return named;
  }

  @override
  Future<bool> open(CodeLine line) async {
    final path = p.joinAll([folder, ...p.posix.split(line.file)]);
    final (command, arguments) = switch (Platform.operatingSystem) {
      "macos" => ("open", [path]),
      "windows" => ("explorer", [path]),
      _ => ("xdg-open", [path]),
    };
    try {
      final result = await Process.run(command, arguments);
      return result.exitCode == 0 || Platform.isWindows;
    } on ProcessException {
      return false;
    }
  }
}
