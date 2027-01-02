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

  Set<String> changedAfter(void Function() change) {
    final before = app.sources().toSet();
    change();
    return {
      for (final line in app.sources())
        if (!before.contains(line))
          p.basename(p.dirname(line.substring(0, line.lastIndexOf(" ")))),
    };
  }

  test("a change in a package at a full path asks for a new app", () {
    expect(changedAfter(() => write("my kit/pubspec.yaml", "name: 'my kit'")), {
      "my kit",
    }, reason: "Nothing keeps the files of a path dependency as they are");
  });

  test("a change counts when the file is as long and as old", () {
    expect(
      changedAfter(() {
        final file = File(
          p.join(folder.path, "talks", "launcher", "pubspec.yaml"),
        );
        final at = file.lastModifiedSync();
        file
          ..writeAsStringSync("name: Launcher")
          ..setLastModifiedSync(at);
      }),
      {"launcher"},
      reason: "Only what is in a file says whether it is the same",
    );
  });

  test("a package that pub downloaded and Dart code do not count", () {
    expect(
      changedAfter(() {
        write("cache/thing/pubspec.yaml", "name: other");
        write("my kit/lib/code.dart", "const size = 2;");
      }),
      isEmpty,
      reason: "The one never changes, and a restart brings the other",
    );
  });
}
