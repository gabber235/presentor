import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  test("an app opens when what it opens with fails", () async {
    final said = <Object>[];
    FlutterError.onError = (details) => said.add(details.exception);
    addTearDown(() => FlutterError.onError = FlutterError.presentError);
    runPresentor(
      const SizedBox(),
      title: "Talk",
      opens: () => throw StateError("read failed"),
    );
    await Future<void>.delayed(100.ms);
    expect(
      WidgetsBinding.instance.sendFramesToEngine,
      isTrue,
      reason: "It opens without",
    );
    expect(said, [isStateError], reason: "Who made it reads what is wrong");
  });
}
