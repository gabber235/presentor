import "package:flutter_test/flutter_test.dart";
import "package:presentor/src/platform/saved_files.dart";

void main() {
  test("every name has a file of its own", () {
    const names = [
      "Team A",
      "Team_A",
      "team a",
      "Team A?",
      "\u7d20\u6570",
      "\u5947\u6570",
      "CON",
      "",
    ];
    final files = names.map(savedNameOf).toList();
    expect(
      {for (final file in files) file.toLowerCase()},
      hasLength(names.length),
      reason: "One show should never open or replace what another one saved",
    );
    expect(
      files,
      names.map(savedNameOf),
      reason: "The next launch should find the same file",
    );
    expect(
      files.first,
      startsWith("Team_A"),
      reason: "People should recognise the file",
    );
  });

  test("a name of any length makes a file every disk takes", () {
    final long = savedNameOf("\u7d20\u6570 and more " * 100);
    expect(long.length, lessThan(100), reason: "Disks take about 250");
    expect(
      long,
      matches(RegExp(r"^[A-Za-z0-9_]+$")),
      reason: "Nothing in it should mean something to a file system",
    );
  });
}
