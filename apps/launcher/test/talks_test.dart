// Plays every talk, so CI runs it when core or the launcher changes and
// every night, not for a change to one talk.
@Tags(["guard"])
library;

import "package:flutter_test/flutter_test.dart";
import "package:launcher/talks.g.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor_launcher/presentor_launcher.dart";

import "support/plays.dart";
import "support/talk_lists.dart";

void main() {
  for (final MapEntry(key: id, value: deck) in flatTalks.entries) {
    testPlays(id, deck);
  }

  for (final MapEntry(key: id, value: deck) in talks.entries) {
    testWidgets("renders a still of every slide of $id in the picker", (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(LauncherApp(talks: {id: deck}));
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        tester.takeException(),
        isNull,
        reason: "Every slide of $id should settle and be captured as a still",
      );
    });
  }
}
