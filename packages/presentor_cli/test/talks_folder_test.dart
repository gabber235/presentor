import "dart:io";

import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("talks_folder"));
  tearDown(() => folder.deleteSync(recursive: true));

  WorkspacePackage package(String name, String pubspec) {
    final dir = Directory("${folder.path}/$name")..createSync();
    File("${dir.path}/pubspec.yaml").writeAsStringSync(pubspec);
    return WorkspacePackage(name, dir.path);
  }

  test("reads the presentor section of a pubspec", () {
    final talk = package("starlink", """
name: starlink
dependencies:
  presentor:
    path: ../
presentor:
  deck: starlinkDeck
""");
    expect(talk.settings, {"deck": "starlinkDeck"});
    expect(talk.dependencies, {"presentor"});
    expect(package("plain", "name: plain\n").settings, isEmpty);
  });

  test("lists every talk with sorted imports", () {
    final source = talksSource([
      Talk(package("starlink", "name: starlink\n"), "starlinkDeck"),
      Talk(package("bits", "name: bits\n"), "bitsDeck"),
    ]);
    expect(
      source,
      contains(
        'import "package:bits/bits.dart" as talk_bits;\n'
        'import "package:presentor/presentor.dart";\n'
        'import "package:starlink/starlink.dart" as talk_starlink;\n',
      ),
    );
    expect(source, contains('"starlink": talk_starlink.starlinkDeck,'));
    expect(
      source.indexOf('"starlink"'),
      lessThan(source.indexOf('"bits"')),
      reason: "talks keep the workspace order",
    );
  });
}
