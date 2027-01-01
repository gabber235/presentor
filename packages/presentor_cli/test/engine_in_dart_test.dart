import "dart:io";

import "package:path/path.dart" as p;
import "package:test/test.dart";

void main() {
  test("the 3D engine loads in a program without Flutter", () async {
    final root = p.normalize(p.join(Directory.current.path, "..", ".."));
    final folder = Directory.systemTemp.createTempSync("engine");
    addTearDown(() => folder.deleteSync(recursive: true));
    final program = File(p.join(folder.path, "loads.dart"))
      ..writeAsStringSync("""
import "package:scene3d/scene.dart";

void main() => print(Scene);
""");
    final run = await Process.run(Platform.resolvedExecutable, [
      "--packages=${p.join(root, ".dart_tool", "package_config.json")}",
      program.path,
    ]);
    expect(
      "${run.stdout}".trim(),
      "Scene",
      reason:
          "Its tools, such as those that build shaders, run in plain Dart: "
          "${run.stderr}",
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
