import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_app.dart";

/// A command of its own that uses a [KeptApp], for `kept_app_test.dart`, as
/// `presentor deck` does:
///
///     run <app as JSON> <code> <until> <sources as JSON>   prints what came of it
///     close <place>             prints how many are still drawing
Future<void> main(List<String> arguments) async {
  switch (arguments) {
    case ["deck", KeptApp.command, final folder]:
      await KeptApp.keep(Directory(folder), find: () async => _AnyCard());
    case ["run", final app, final code, final until, final sources]:
      final built = BuiltApp.fromJson(jsonDecode(app) as Map<String, Object?>);
      try {
        final kept = await KeptApp.of(built, code: code);
        await kept.ready();
        final run = await kept.run(
          code,
          until: File(until),
          sources: (jsonDecode(sources) as Map).cast<String, String>(),
        );
        kept.leave();
        stdout.writeln("${run.succeeded}: ${run.said}");
      } on NoCard catch (error) {
        stdout.writeln("no card: ${error.reason}");
      }
    case ["close", final place]:
      final left = await KeptApp.closeAll(Directory(place));
      stdout.writeln("${left.drawing}");
      if (left.stuck > 0) stdout.writeln("${left.stuck} stuck");
  }
  await stdout.flush();
  exit(0);
}

class _AnyCard implements GraphicsCard {
  @override
  Map<String, String> get environment => const {};

  @override
  Future<void> close() async {}
}
