import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "busy_card.dart";
import "room.dart";
import "support.dart";

void main() {
  testWidgets("a space that leaves no longer waits for a card that is stuck", (
    tester,
  ) async {
    final stage = Stage(
      tester,
      room("gone", const Light(sun: 0, power: 2), things: [ball]),
      use: DrawnFor.audience,
    );
    await stage.start();
    final finish = tester.makeCardBusy();
    await tester.goOnUntilCardIsStuck();
    final space = stage.space;
    expect(space.isWarming, isTrue, reason: "It waits while it shows");
    await tester.pumpWidget(const SizedBox());
    for (var round = 0; round < 15 && space.isWarming; round++) {
      await tester.goOn();
    }
    expect(
      space.isWarming,
      isFalse,
      reason: "The card may never answer, and would hold all of it until then",
    );
    finish();
  }, timeout: roomTime);
}
