import "dart:async";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  test("an app opens when what it opens with takes long", () async {
    runPresentor(
      const SizedBox(),
      title: "Talk",
      opens: () => Completer<void>().future,
    );
    expect(
      WidgetsBinding.instance.sendFramesToEngine,
      isFalse,
      reason: "Setup: the first frame waits",
    );
    await Future<void>.delayed(2200.ms);
    expect(
      WidgetsBinding.instance.sendFramesToEngine,
      isTrue,
      reason: "It waits two seconds at most",
    );
  });
}
