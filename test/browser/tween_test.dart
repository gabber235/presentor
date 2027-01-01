@TestOn("browser")
library;

import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  test("a double between whole numbers moves smoothly in a browser", () {
    final signals = Signals();
    final faded = Signal.constant(0.0);
    final counted = Signal.constant(0);
    final player = ScriptPlayer(signals)
      ..play(
        [
          faded(1, 1.seconds, from: 0, curve: Curves.linear),
          counted(10, 1.seconds, from: 0, curve: Curves.linear),
        ].all(),
      )
      ..advance(260.ms);
    expect(
      signals.read(faded),
      closeTo(0.26, 0.001),
      reason: "A fade does not jump, though 0.0 is an int in a browser",
    );
    expect(signals.read(counted), 3, reason: "A count shows whole numbers");
    player.dispose();
  });
}
