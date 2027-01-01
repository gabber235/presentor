// Plays every talk, so CI runs it when core or the launcher changes and
// every night, not for a change to one talk.
@Tags(["guard"])
library;

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:launcher/talks.g.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

void main() {
  test("no thread of any talk plays its step a thousand times a frame", () {
    Animator.debugForgetSpinWarnings();
    final warnings = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = warnings.add;
    addTearDown(() => FlutterError.onError = previous);

    for (final MapEntry(key: name, value: deck) in talks.entries) {
      Playthrough(deck.slides).worldAt(deck.slides.length);
      expect(
        [for (final warning in warnings) warning.exceptionAsString()],
        isEmpty,
        reason:
            "Every thread of $name should take a frame per step once its "
            "wait is over",
      );
    }
  });
}
