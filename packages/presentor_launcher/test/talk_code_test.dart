import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_launcher/src/studio/talk_code.dart";
import "package:presentor_launcher/src/studio/talk_code_io.dart";

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("talk_code"));
  tearDown(() => folder.deleteSync(recursive: true));

  void write(String path, List<String> lines) => File("${folder.path}/$path")
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(lines.join("\n"));

  test("finds the line that plays a sound before one that only names it", () {
    write("lib/a.dart", ["", 'const title = "fire";']);
    write("lib/slides/b.dart", ["", "", "SoundTrack('fire'),"]);

    expect(
      TalkCodeFiles(folder.path).lineNaming("fire"),
      completion(const CodeLine("lib/slides/b.dart", 3)),
      reason: "the line with the track is where the sound is changed",
    );
  });

  test("finds nothing for a name no line writes out", () {
    write("lib/a.dart", ['SoundTrack("fireplace")']);

    expect(
      TalkCodeFiles(folder.path).lineNaming("fire"),
      completion(isNull),
      reason: "a part of another name is no match",
    );
  });
}
