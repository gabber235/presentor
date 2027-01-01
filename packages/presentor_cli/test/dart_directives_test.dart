import "dart:convert";
import "dart:io";

import "package:analyzer/dart/analysis/utilities.dart";
import "package:analyzer/dart/ast/ast.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/dart_directives.dart";
import "package:test/test.dart";

const _root = "../..";

/// The URIs in the directives of [source], as Dart itself reads them.
List<String> _asDartReads(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  return [
    for (final directive in unit.directives.whereType<UriBasedDirective>()) ...[
      directive.uri.stringValue!,
      if (directive is NamespaceDirective)
        for (final other in directive.configurations) other.uri.stringValue!,
    ],
  ];
}

/// What the checks of this repository read in [files]: the URIs of each, and
/// which of them they cannot read.
(Map<String, List<String>>, List<String>) _asTheChecksRead(List<String> files) {
  final result = Process.runSync("awk", [
    "-f",
    "$_root/.github/scripts/dart_heads.awk",
    ...files,
  ]);
  expect(result.exitCode, 0, reason: "awk should run: ${result.stderr}");
  final uris = {for (final file in files) file: <String>[]};
  final unclear = <String>[];
  for (final line in const LineSplitter().convert("${result.stdout}")) {
    switch (line.split(" ")) {
      case ["import", final file, final uri]:
        uris[file]!.add(uri);
      case ["unclear", final file]:
        unclear.add(file);
    }
  }
  return (uris, unclear);
}

const _tops = {
  "two files on one line": 'export "a.dart" if (dart.library.io) "b.dart";',
  "two directives on one line":
      'import "a.dart";import "b.dart";part "c.dart";',
  "a raw text": """
import r"a.dart";
export r'b.dart';
""",
  "a text in parts and one with three quotes": """
import "a" 'b' r"c.dart";
import '''d.dart''';
""",
  "a directive over several lines": """
import
    'a.dart' // the "one.dart" for most
    if (dart.library.io /* not "two.dart"; */ )
      'b.dart'
    if (dart.library.js_interop == "true") "c.dart"
    deferred as later
    show One, Two hide Three;
""",
  "comments": """
#!/usr/bin/env dart
// import "one.dart";
/* import "two.dart";
   /* in another */ import "three.dart"; */
/// The `import "four.dart";` of a description.
import "a.dart";
""",
  "annotations and a name": """
@Tags(["slow", 'import "one.dart";', r"x)"])
@TestOn("linux")
@deprecated
library some.name;

import "a.dart";
""",
  "a part of another file": """
part of "one.dart";
part of some.name;
""",
  "a text further down": """
import "a.dart";

const made = '''
import "one.dart";
''';
""",
  "a name that starts like a directive": """
import "a.dart";
importer() => "one.dart";
""",
  "nothing": "",
};

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("directives"));
  tearDown(() => folder.deleteSync(recursive: true));

  _tops.forEach((name, source) {
    test("finds the files of $name", () {
      expect(
        directiveUris(source),
        _asDartReads(source),
        reason: "It should find what Dart finds",
      );
    });

    test("finds the files of $name in a check", () {
      final file = p.join(folder.path, "top.dart");
      File(file).writeAsStringSync(source);
      final (uris, unclear) = _asTheChecksRead([file]);
      expect(unclear, isEmpty, reason: "It is plain Dart");
      expect(
        uris[file],
        _asDartReads(source),
        reason: "It should find what Dart finds",
      );
    }, testOn: "!windows");
  });

  for (final source in [
    r'import "a\u002edart";',
    'import "a.dart',
    "import later;",
    '/* import "a.dart";',
    '@Tags(["slow"',
  ]) {
    test("a check says that it cannot read $source", () {
      final file = p.join(folder.path, "top.dart");
      File(file).writeAsStringSync(source);
      final (_, unclear) = _asTheChecksRead([file]);
      expect(unclear, [
        file,
      ], reason: "What it does not know should not look like no import");
    }, testOn: "!windows");
  }

  test("finds what Dart finds in every file of this repository", () {
    final listed = Process.runSync("git", [
      "ls-files",
      "--",
      "*.dart",
    ], workingDirectory: _root);
    final files = [
      for (final path in const LineSplitter().convert("${listed.stdout}"))
        if (File(p.join(_root, path)).existsSync()) p.join(_root, path),
    ];
    final expected = {
      for (final file in files)
        file: _asDartReads(File(file).readAsStringSync()),
    };
    expect(
      {
        for (final file in files)
          file: directiveUris(File(file).readAsStringSync()),
      },
      expected,
      reason: "The command line should read a file as Dart does",
    );
    if (Platform.isWindows) return;
    final (uris, unclear) = _asTheChecksRead(files);
    expect(unclear, isEmpty, reason: "The checks should read every file");
    expect(
      uris,
      expected,
      reason: "The checks should read a file as Dart does",
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
