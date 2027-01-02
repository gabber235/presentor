import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;
  late HiddenApp app;

  File write(String name, String text) => File(p.join(folder.path, name))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    folder = Directory(
      Directory.systemTemp
          .createTempSync("hidden_app")
          .resolveSymbolicLinksSync(),
    );
    const packages = {
      "talks/launcher": "path",
      "my kit": "path",
      "cache/thing": "hosted",
    };
    for (final place in packages.keys) {
      write("$place/pubspec.yaml", "name: ${p.basename(place)}");
      write("$place/lib/code.dart", "const size = 1;");
    }
    write("talks/pubspec.yaml", "name: talks");
    write(
      "talks/pubspec.lock",
      jsonEncode({
        "packages": {
          for (final MapEntry(key: place, value: source) in packages.entries)
            p.basename(place): {"source": source},
        },
      }),
    );
    write(
      "talks/.dart_tool/package_config.json",
      jsonEncode({
        "packages": [
          for (final place in packages.keys)
            {
              "name": p.basename(place),
              "rootUri": "${Directory(p.join(folder.path, place)).uri}",
            },
        ],
      }),
    );
    app = HiddenApp(
      WorkspacePackage("launcher", p.join(folder.path, "talks", "launcher")),
    );
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Set<String> changedAfter(void Function() change, {File? sketch}) {
    final before = app.codeWith(sketch: sketch)!;
    change();
    final after = app.codeWith(sketch: sketch)!;
    return {
      for (final MapEntry(key: path, :value) in after.entries)
        if (before[path] != value) p.basename(p.dirname(p.dirname(path))),
    };
  }

  test("a change in a package at a full path counts", () {
    expect(
      changedAfter(() => write("my kit/lib/code.dart", "const size = 2;")),
      {"my kit"},
      reason: "Nothing keeps the files of a path dependency as they are",
    );
  });

  test("a change counts when the file is as long and as old", () {
    expect(
      changedAfter(() {
        final file = File(
          p.join(folder.path, "talks", "launcher", "lib", "code.dart"),
        );
        final at = file.lastModifiedSync();
        file
          ..writeAsStringSync("const size = 2;")
          ..setLastModifiedSync(at);
      }),
      {"launcher"},
      reason: "Only what is in a file says whether it is the same",
    );
  });

  test("a package that pub downloaded does not count", () {
    expect(
      changedAfter(() => write("cache/thing/lib/code.dart", "const size = 2;")),
      isEmpty,
      reason: "Those never change, and there are many",
    );
  });

  test("what a sketch takes in counts", () {
    final sketch = write("try/it/sketch.dart", 'import "parts.dart";');
    write("try/it/parts.dart", "const size = 1;");
    expect(
      changedAfter(
        () => write("try/it/parts.dart", "const size = 2;"),
        sketch: sketch,
      ),
      {"try"},
      reason: "It is outside every package",
    );
    write("try/it/parts.dart", "import 'lost");
    expect(
      app.codeWith(sketch: sketch),
      isNull,
      reason: "Nobody can tell what this one takes in",
    );
  });
}
