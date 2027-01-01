import "dart:convert";
import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  late Directory root;
  late SharedFiles shared;

  setUp(() {
    root = Directory.systemTemp.createTempSync("shared_files");
    shared = SharedFiles(p.join(root.path, ".files"));
  });
  tearDown(() => root.deleteSync(recursive: true));

  void place(String text, String path) =>
      shared.place(utf8.encode(text), p.join(root.path, path));
  List<FileSystemEntity> kept() => Directory(shared.folder).listSync();

  test("the same contents are kept once and read the same everywhere", () {
    place("a picture", "one/photo.png");
    place("a picture", "two/deep/photo.png");
    expect(kept(), hasLength(1), reason: "equal files should share one copy");
    expect(
      [
        for (final path in ["one/photo.png", "two/deep/photo.png"])
          File(p.join(root.path, path)).readAsStringSync(),
      ],
      ["a picture", "a picture"],
      reason: "each place should read as a file of its own",
    );
  });

  test("a damaged shared file is written again for the next one", () {
    place("a picture", "one/photo.png");
    (kept().single as File).writeAsStringSync("damaged");
    place("a picture", "two/photo.png");
    expect(
      File(p.join(root.path, "two/photo.png")).readAsStringSync(),
      "a picture",
      reason: "old damage should not spread to a new recording",
    );
  });

  test("a file goes once nothing uses it", () {
    place("a picture", "one/photo.png");
    place("another", "two/photo.png");
    Directory(p.join(root.path, "one")).deleteSync(recursive: true);
    shared.sweep(root.path);
    expect(
      File(p.join(root.path, "two/photo.png")).readAsStringSync(),
      "another",
      reason: "what is still used should stay",
    );
    expect(kept(), hasLength(1), reason: "what nothing uses should go");
  });

  test("a file placed again takes the place of what an earlier try left", () {
    place("a picture", "one/photo.png");
    place("a picture", "one/photo.png");
    expect(
      File(p.join(root.path, "one/photo.png")).readAsStringSync(),
      "a picture",
      reason: "saving a performance is tried again after a failure",
    );
  });

  test("a file being placed is never removed by another program", () async {
    final (folder, users) = (shared.folder, root.path);
    final done = File(p.join(root.path, "done"));
    final sweeping = Isolate.run(() {
      var sweeps = 0;
      while (!File(p.join(users, "done")).existsSync()) {
        try {
          SharedFiles(folder).sweep(users);
          sweeps++;
        } on FileSystemException {
          continue;
        }
      }
      return sweeps;
    });
    final missing = <int>[];
    final watch = Stopwatch()..start();
    for (var turn = 0; watch.elapsed < 1.seconds; turn++) {
      place("a picture", "$turn/photo.png");
      for (final file in kept().whereType<File>()) {
        try {
          file.setLastModifiedSync(DateTime.utc(2020));
        } on FileSystemException {
          continue;
        }
      }
      if (!File(p.join(root.path, "$turn/photo.png")).existsSync()) {
        missing.add(turn);
      }
      Directory(p.join(root.path, "$turn")).deleteSync(recursive: true);
    }
    done.createSync();
    expect(await sweeping, isPositive, reason: "the sweep should have run");
    expect(missing, isEmpty, reason: "a new recording needs its files");
  });

  test("moving everything together keeps every file", () {
    place("a picture", "one/photo.png");
    final moved = root.renameSync("${root.path}_moved");
    expect(
      File(p.join(moved.path, "one/photo.png")).readAsStringSync(),
      "a picture",
      reason: "a moved settings folder should not lose its recordings",
    );
    moved.renameSync(root.path);
  });
}
