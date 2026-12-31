@TestOn("linux")
library;

import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:test/test.dart";

const _header = "linux/runner/amd_lost_depth.h";

/// The real file of the launcher in a program that says what the driver
/// would read.
void main() {
  final root = Directory.systemTemp.createTempSync("amd");
  final program = p.join(root.path, "ask");

  setUpAll(() {
    File(
      p.join(root.path, "amd_lost_depth.h"),
    ).writeAsStringSync(spaceRunnerFiles[_header]!);
    final source = File(p.join(root.path, "ask.cc"))
      ..writeAsStringSync("""
#include <stdio.h>

#include "amd_lost_depth.h"

int main(int argc, char** argv) {
  KeepDepthOnAmdCards(argv[1]);
  const char* value = getenv("AMD_DEBUG");
  printf("%s", value == nullptr ? "not set" : value);
}
""");
    final made = Process.runSync("c++", [
      "-std=c++14",
      "-Wall",
      "-Werror",
      source.path,
      "-o",
      program,
    ]);
    expect(made.exitCode, 0, reason: "The file compiles: ${made.stderr}");
  });

  tearDownAll(() => root.deleteSync(recursive: true));

  String driverReads({required List<String> cards, String? already}) {
    final drm = root.createTempSync("drm");
    for (final (index, vendor) in cards.indexed) {
      File(p.join(drm.path, "card$index", "device", "vendor"))
        ..createSync(recursive: true)
        ..writeAsStringSync("$vendor\n");
    }
    Directory(p.join(drm.path, "card0-DP-1")).createSync();
    return Process.runSync(
      program,
      [drm.path],
      includeParentEnvironment: false,
      environment: {"AMD_DEBUG": ?already},
    ).stdout.toString();
  }

  test("an AMD card gets depth that is not packed", () {
    expect(
      driverReads(cards: ["0x1002"]),
      "nohyperz",
      reason: "Its driver would lose blocks of depth",
    );
    expect(
      driverReads(cards: ["0x8086", "0x1002"]),
      "nohyperz",
      reason: "The AMD card can be the second one",
    );
  });

  test("other cards are left alone", () {
    for (final cards in [
      ["0x10de"],
      ["0x8086"],
      ["0x10de", "0x8086"],
      <String>[],
    ]) {
      expect(
        driverReads(cards: cards),
        "not set",
        reason: "There is no AMD card among $cards",
      );
    }
  });

  test("a value the user has set stays", () {
    for (final value in ["info", "nodcc,nohyperz", ""]) {
      expect(
        driverReads(cards: ["0x1002"], already: value),
        value,
        reason: "The user chose \"$value\"",
      );
    }
  });

  test("the setting is made before the display opens, on Linux only", () {
    final linux = spaceRunnerFiles["linux/runner/my_application.cc"]!;
    expect(
      linux.split("MyApplication* my_application_new() {").last.trimLeft(),
      startsWith("KeepDepthOnAmdCards();"),
      reason: "It is the first thing the launcher does",
    );
    for (final MapEntry(key: path, value: text) in spaceRunnerFiles.entries) {
      if (path.startsWith("linux/")) continue;
      expect(
        text,
        isNot(anyOf(contains("AMD_DEBUG"), contains("amd_lost_depth"))),
        reason: "$path is not for Linux",
      );
    }
  });

  test("every runner of this repository that draws 3D has the same file", () {
    String bare(String text) =>
        text.split("\n").skipWhile((line) => line.startsWith("//")).join("\n");
    for (final folder in ["apps/launcher", "packages/presentor_3d/example"]) {
      String read(String path) =>
          File(p.join("..", "..", folder, path)).readAsStringSync();
      expect(
        bare(read(_header)),
        bare(spaceRunnerFiles[_header]!),
        reason: "$folder should say and do what the template does",
      );
      expect(
        read(linuxRunner),
        allOf(
          contains('#include "amd_lost_depth.h"'),
          contains(
            "MyApplication* my_application_new() {\n  KeepDepthOnAmdCards();",
          ),
        ),
        reason: "$folder should use it before the display opens",
      );
    }
  });
}
