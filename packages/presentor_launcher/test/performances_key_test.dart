import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_launcher/src/studio/performances_key.dart";

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync("performances_key"));
  tearDown(() => root.deleteSync(recursive: true));

  Directory folder(String name) =>
      Directory("${root.path}/$name")..createSync(recursive: true);

  test("a moved talks folder still finds its performances", () {
    final talks = folder("talks");
    final key = PerformancesKey(talks.path)..keep();
    final moved = talks.renameSync("${root.path}/elsewhere");
    expect(
      PerformancesKey(moved.path).value,
      key.value,
      reason: "the performances should not go out of sight with a move",
    );
  });

  test("two folders with one name keep their performances apart", () {
    expect(
      PerformancesKey(folder("a/talks").path).value,
      isNot(PerformancesKey(folder("b/talks").path).value),
      reason: "a folder that never recorded should not show another's",
    );
  });

  test("a talks folder without a performance is left as it is", () {
    final talks = folder("talks");
    expect(
      PerformancesKey(talks.path).value,
      isNotEmpty,
      reason: "a key should be there to look for performances",
    );
    expect(
      talks.listSync(),
      isEmpty,
      reason: "looking for performances should write nothing",
    );
  });

  test("a key that leads out of the settings folder is not followed", () {
    final talks = folder("talks");
    final made = PerformancesKey(talks.path).value;
    File("${talks.path}/${PerformancesKey.file}")
      ..createSync(recursive: true)
      ..writeAsStringSync("../../elsewhere\n");
    expect(
      PerformancesKey(talks.path).value,
      made,
      reason: "a file of the talks folder should not choose any path",
    );
  });
}
