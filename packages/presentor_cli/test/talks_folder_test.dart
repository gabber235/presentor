import "dart:convert";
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

  group("a workspace", () {
    void member(String path, [String more = ""]) =>
        File("${folder.path}/$path/pubspec.yaml")
          ..createSync(recursive: true)
          ..writeAsStringSync("""
name: ${path.split("/").last.replaceAll("-", "_")}
environment: {sdk: ^3.12.0}
resolution: workspace
$more
""");
    void root(String workspace) =>
        File("${folder.path}/pubspec.yaml").writeAsStringSync("""
name: talks
environment: {sdk: ^3.12.0}
workspace: $workspace
""");

    String real(String path) => Directory(path).resolveSymbolicLinksSync();

    /// The folder of each package as pub lists them.
    Set<String> ofPub() {
      final said = Process.runSync(Platform.resolvedExecutable, [
        ...["pub", "workspace", "list", "--json"],
      ], workingDirectory: folder.path);
      expect(said.exitCode, 0, reason: "${said.stderr}");
      return {
        for (final entry
            in (jsonDecode(said.stdout as String) as Map)["packages"] as List)
          real((entry as Map)["path"] as String),
      };
    }

    test("with globs and workspaces of its own is read as pub does", () {
      root("[launcher, 'talks/*', 'kits/{a,b}', plain-kit]");
      member("launcher", "presentor: {launcher: true}");
      member("talks/zebra", "presentor: {deck: zebraDeck}");
      member("talks/ant", "presentor: {deck: antDeck}\nworkspace: ['parts/*']");
      member("talks/ant/parts/leg", "presentor: {deck: legDeck}");
      member("kits/a");
      member("kits/b");
      member("kits/c");
      member("plain-kit");
      Directory("${folder.path}/talks/notes").createSync();
      File("${folder.path}/talks/readme.md").writeAsStringSync("Mine");

      final read = TalksFolder.read(folder.path);
      expect(
        {for (final package in read.packages) real(package.path)},
        ofPub(),
        reason: "a talk that runs should be seen by every command",
      );
      expect(
        [for (final talk in read.talks) talk.id],
        ["ant", "leg", "zebra"],
        reason: "a glob gives them by name, the same on every computer",
      );
    });

    test("that lists a folder without a package says which", () {
      root("[launcher, gone, 'talks/*']");
      member("launcher", "presentor: {launcher: true}");
      expect(
        () => TalksFolder.find(folder),
        throwsA(
          isA<TalksFolderException>().having(
            (error) => error.message,
            "message",
            allOf(contains("gone"), contains("talks/*")),
          ),
        ),
        reason: "a talk that was moved should not be left out in silence",
      );
    });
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
