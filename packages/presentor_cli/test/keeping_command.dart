import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_timing/presentor_timing.dart";

/// A command of its own that uses a [KeptApp], for `kept_app_test.dart`, as
/// `presentor deck` does:
///
///     run <app as JSON> <code> <start> <end>   prints what came of it
///     close <place>   prints how many are still drawing
Future<void> main(List<String> arguments) async {
  switch (arguments) {
    case ["deck", KeptApp.command, final folder]:
      await IOOverrides.runWithIOOverrides(
        () => KeptApp.keep(
          Directory(folder),
          find: ({onDesktop = true}) async => _AnyCard(isOfDesktop: onDesktop),
          patience: 2.seconds,
        ),
        _OldFiles(),
      );
    case ["run", final app, final code, final start, final end]:
      final built = BuiltApp.fromJson(jsonDecode(app) as Map<String, Object?>);
      try {
        final kept = await _alone(built.place, () => KeptApp.of(built));
        await kept.ready();
        final run = await kept.run(code, start: File(start), end: File(end));
        kept.leave();
        stdout.writeln("${run.succeeded}: ${run.said}");
      } on NoCard catch (error) {
        stdout.writeln("no card: ${error.reason}");
      }
    case ["close", final place]:
      final left = await _alone(
        Directory(place),
        () => KeptApp.closeAll(Directory(place)),
      );
      stdout.writeln("${left.drawing}");
      if (left.stuck > 0) stdout.writeln("${left.stuck} stuck");
  }
  await stdout.flush();
  exit(0);
}

Future<T> _alone<T>(Directory place, Future<T> Function() body) =>
    TestStart(place.parent.path).alone(body);

class _AnyCard implements GraphicsCard {
  _AnyCard({required this.isOfDesktop});

  @override
  final bool isOfDesktop;

  @override
  Map<String, String> get environment => {"SCREEN": "$isOfDesktop"};

  @override
  Future<void> close() async {}
}

/// A disk on which a file whose text starts with `is dated` is as old as this
/// program.
final class _OldFiles extends IOOverrides {
  @override
  FileStat statSync(String path) {
    final stat = super.statSync(path);
    final isDated =
        stat.type == FileSystemEntityType.file &&
        p.basename(path) == "main.dart" &&
        File(path).readAsStringSync().startsWith("is dated");
    return isDated ? super.statSync(Platform.resolvedExecutable) : stat;
  }
}
