import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_test/src/deck_tool.dart";

class _Talk extends Slide {
  const _Talk();

  @override
  String get id => "Talk";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("hello", (ref) sync* {
      ref
        ..say("Hello there.")
        ..plan(1.seconds);
    });
    yield ref.stage("answer", (ref) sync* {
      ref
        ..say("It is Paris.", secret: true)
        ..plan(1.seconds);
    });
    yield ref.stage("bye", (ref) sync* {
      ref
        ..say("Bye.")
        ..plan(1.seconds);
    });
  }
}

const _deck = Deck(title: "Talk", slides: [_Talk()], designSize: Size(160, 90));

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("film_captions"));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> film(WidgetTester tester, List<String> options) =>
      runDeckRequest(
        tester,
        {"talk": _deck},
        DeckRequest.parse([
          ...["film", "talk", "--fps", "10"],
          ...["--output", "${folder.path}/talk.mp4", ...options],
        ]).forRun(deck: "talk", out: "${folder.path}/out"),
      );

  testWidgets("a film with captions says what the talk says on its clock", (
    tester,
  ) async {
    await film(tester, ["--captions", "--range", "500ms..3000ms"]);
    expect(File("${folder.path}/talk.srt").readAsStringSync(), """
1
00:00:00,000 --> 00:00:00,500
Hello there.

2
00:00:01,500 --> 00:00:02,500
Bye.
""", reason: "each line should show with its stage, and no secret");
    expect(
      File("${folder.path}/talk.vtt").readAsStringSync(),
      startsWith("WEBVTT\n\n00:00:00.000 --> 00:00:00.500\nHello there."),
      reason: "a web page should get the same lines",
    );
  });

  testWidgets("a film writes no captions by itself", (tester) async {
    await film(tester, const []);
    expect(
      folder.listSync().map((file) => file.uri.pathSegments.last),
      isNot(contains("talk.srt")),
      reason: "only a film that is asked for captions should write them",
    );
  });
}
