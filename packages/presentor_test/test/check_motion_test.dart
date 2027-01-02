import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/presentor_test.dart";

final _isOpen = Signal.constant(false, debugLabel: "isOpen");

/// A slide with a widget that moves by itself, in a stage long enough to be
/// checked in parts.
class _Door extends Slide {
  const _Door();

  @override
  String get id => "Door";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("opens", (ref) sync* {
      yield wait(1.seconds);
      yield _isOpen.set(true);
      yield wait(3.seconds);
    });
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Align(
      alignment: Alignment.centerLeft,
      child: AnimatedContainer(
        duration: 2.seconds,
        width: ref.watch(_isOpen) ? 300 : 20,
        height: 120,
        color: const Color(0xFF3366CC),
      ),
    ),
  );
}

void main() {
  setUpAll(loadAppFonts);
  setUp(Playthrough.forgetShared);

  testWidgets("the motion of a stage is the same in parts as in one go", (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync("check_motion");
    addTearDown(() => folder.deleteSync(recursive: true));

    Future<Map<String, Object?>> seen({required bool isWhole}) async {
      final out = Directory("${folder.path}/$isWhole");
      Directory(
        "${out.path}/${FilmProgress.shared}",
      ).createSync(recursive: true);
      await runDeckRequest(
        tester,
        {
          "my_talk": Deck(
            title: "My talk",
            designSize: const Size(320, 180),
            slides: const [_Door()],
          ),
        },
        DeckRequest.parse(const [
          "check",
          "my_talk",
        ]).forRun(deck: "my_talk", out: out.path, hasDepth: isWhole),
      );
      final report = jsonDecode(
        File("${out.path}/report.json").readAsStringSync(),
      );
      final [stage] = (report as Map)["stages"] as List;
      return ((stage as Map)["seen"] as Map).cast<String, Object?>();
    }

    final whole = await seen(isWhole: true);
    final parts = await seen(isWhole: false);
    expect(
      parts["motion"],
      whole["motion"],
      reason: "What a widget does by itself goes on from part to part",
    );
    expect(parts["findings"], whole["findings"], reason: "So do the findings");
  });
}
