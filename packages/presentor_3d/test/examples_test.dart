import "dart:io";

import "package:flutter/widgets.dart" show Color;
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "examples/camera_path.dart" as path;
import "examples/shifted_shot.dart" as shifted;

/// The code of [text] without what formatting makes of it.
String _bare(String text) => text.replaceAll(RegExp(r"\s+"), "");

void main() {
  test("the examples of the camera settings are the ones that run here", () {
    final docs = _bare(
      File("lib/src/studio/space_knobs.dart")
          .readAsLinesSync()
          .map((line) {
            return line.trimLeft().replaceFirst("///", "");
          })
          .join("\n"),
    );
    for (final name in ["camera_path", "shifted_shot"]) {
      final code = File("test/examples/$name.dart")
          .readAsLinesSync()
          .skipWhile((line) => line.startsWith("import ") || line.isEmpty)
          .join("\n");
      expect(
        docs,
        contains(_bare(code)),
        reason: "The documentation should show $name as it runs",
      );
    }
  });

  test("a shot that is worked out follows the setting it is made from", () {
    final signals = Signals();
    expect(
      signals.read(shifted.air.camera),
      shifted.behind.shifted(0, 0, 0),
      reason: "It should start at the shot of the setting",
    );
    signals.set(shifted.bumps, 7.0);
    expect(
      signals.read(shifted.air.camera),
      shifted.behind.shifted(0, 0, 7),
      reason: "It should be shifted by the bumps",
    );
  });

  test("a camera goes along the path it follows", () {
    final signals = Signals();
    final start = signals.read(path.room.camera).toString();
    signals.set(path.seconds, 3.0);
    expect(
      signals.read(path.room.camera).toString(),
      isNot(start),
      reason: "After 3 seconds it should be on its way",
    );
  });

  test("a setting takes no shot that has no numbers to change", () {
    for (final shot in [
      const Shot.page().shifted(1, 2, 3),
      const Shot.page().relativeTo(const Spot(1, 2)),
      path.flight.at(2),
    ]) {
      expect(
        () => shifted.air.shotKnob("low", shot),
        throwsA(
          isArgumentError.having(
            (it) => "${it.message}",
            "message",
            allOf(contains('"low"'), contains("where the setting is read")),
          ),
        ),
        reason: "It should say so where the setting is made, with its name",
      );
    }
  });

  test("a light keeps every colour that nobody changed", () {
    const code = Light(turn: 10);
    final kind = shifted.air.lightKnob("light", code).kind;
    final turned = kind.load(kind.save(code.copyWith(turn: 40)));
    expect(
      turned,
      code.copyWith(turn: 40),
      reason: "The sky is bluer than a saved colour can be, and should stay so",
    );
    const evening = Color(0xffffb070);
    final warm = code.copyWith(sunColor: evening);
    expect(
      kind.load(kind.save(warm)),
      warm,
      reason: "A colour that was changed should come back too",
    );
  });

  test("a light that was saved with all its colours still loads", () {
    const code = Light(turn: 10);
    final kind = shifted.air.lightKnob("light", code).kind;
    final saved = {
      ...kind.save(code.copyWith(turn: 40)) as Map<String, Object?>,
      "color": "#FFFFFF",
      "zenith": "#EFF7FF",
      "horizon": "#102030",
      "ground": "#CEC8C2",
    };
    final light = kind.load(saved);
    expect(
      light.sky.zenith,
      code.sky.zenith,
      reason: "The rounded colour of the code should be the one of the code",
    );
    expect(
      light.sky.horizon,
      const Color(0xff102030),
      reason: "A colour of its own should stay",
    );
  });
}
