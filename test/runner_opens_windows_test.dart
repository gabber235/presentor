@TestOn("mac-os || windows")
library;

import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/src/presentation/presenting_desktop.dart";

void main() {
  test("the test engine keeps the app in one window although Dart sees an "
      "implicit view", () {
    expect(
      PlatformDispatcher.instance.implicitView,
      isNotNull,
      reason:
          "the engine adds the implicit view on every native embedder, so "
          "Dart cannot tell from it whether the runner opened a window",
    );
    expect(
      runnerOpensWindows(),
      isFalse,
      reason:
          "without a desktop runner's engine there is nobody to ask, so the "
          "app should run in the one view it has",
    );
  });
}
