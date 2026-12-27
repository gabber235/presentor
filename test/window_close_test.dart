import "dart:async";
import "dart:ui" show AppExitResponse;

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  testWidgets("closing the main window waits for what is being saved", (
    tester,
  ) async {
    final saving = Completer<AppExitResponse>();
    final listener = AppLifecycleListener(onExitRequested: () => saving.future);
    addTearDown(listener.dispose);
    var closed = false;
    final closing = closeOnceSaved(() => closed = true);
    await tester.pump(5.seconds);
    expect(closed, isFalse, reason: "a recording is still being written");
    saving.complete(AppExitResponse.exit);
    await closing;
    expect(closed, isTrue, reason: "everything is saved now");
  });

  testWidgets("the main window stays while something needs a decision", (
    tester,
  ) async {
    final listener = AppLifecycleListener(
      onExitRequested: () async => AppExitResponse.cancel,
    );
    addTearDown(listener.dispose);
    var closed = false;
    await closeOnceSaved(() => closed = true);
    expect(closed, isFalse, reason: "closing would lose it");
  });
}
