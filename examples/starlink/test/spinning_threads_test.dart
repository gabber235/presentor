import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:starlink/starlink.dart";

void main() {
  test("no thread of the deck plays its step a thousand times a frame", () {
    Animator.debugForgetSpinWarnings();
    final warnings = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = warnings.add;
    addTearDown(() => FlutterError.onError = previous);

    final play = Playthrough(starlinkDeck.slides);
    play.worldAt(starlinkDeck.slides.length);

    expect(
      [for (final warning in warnings) warning.exceptionAsString()],
      isEmpty,
      reason:
          "Every thread of the deck, the received rate chart's included, "
          "should take a frame per step once its wait is over",
    );
  });
}
