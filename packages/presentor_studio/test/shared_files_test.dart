import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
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

  test("a file goes once nothing uses it, and not while it may be needed", () {
    place("a picture", "one/photo.png");
    place("another", "two/photo.png");
    Directory(p.join(root.path, "one")).deleteSync(recursive: true);
    shared.sweep(root.path);
    expect(
      kept(),
      hasLength(2),
      reason: "a file made just now may belong to a recording that is going on",
    );
    shared.sweep(root.path, settled: Duration.zero);
    expect(
      File(p.join(root.path, "two/photo.png")).readAsStringSync(),
      "another",
      reason: "what is still used should stay",
    );
    expect(kept(), hasLength(1), reason: "what nothing uses should go");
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
