import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_timing/presentor_timing.dart";

/// A command of its own that starts in the folder of the first argument as many
/// times as the second says, for `test_start_test.dart`. Each start fills
/// `filling` in that folder as Flutter does, for as many milliseconds as the
/// third says, and says so when another does that at the same moment.
Future<void> main(List<String> arguments) async {
  final [folder, times, fills] = arguments;
  final start = TestStart(folder);
  final path = RegExp(r'File\("(.*)"\)').firstMatch(start.sign)!.group(1)!;
  final sign = File(path.replaceAll(r"\\", r"\").replaceAll(r"\$", r"$"));
  final filling = File(p.join(folder, "filling"));
  for (var i = 0; i < int.parse(times); i++) {
    await start.run(() async {
      try {
        filling.createSync(exclusive: true);
      } on FileSystemException {
        stdout.writeln("collided");
      }
      stdout.writeln("filling");
      await Future<void>.delayed(int.parse(fills).ms);
      if (filling.existsSync()) filling.deleteSync();
      sign.createSync();
      await Future<void>.delayed(5.ms);
    });
  }
}
