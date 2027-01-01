import "dart:async";

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  test("what an app opens with can come from its assets", () async {
    expect(
      () => ServicesBinding.instance,
      throwsA(anything),
      reason: "Setup: no app runs yet",
    );
    final found = Completer<AssetManifest>();
    runPresentor(
      const SizedBox(),
      title: "Talk",
      opens: () async {
        found.complete(AssetManifest.loadFromAssetBundle(rootBundle));
        await found.future;
      },
    );
    expect(
      (await found.future).listAssets(),
      isNotEmpty,
      reason: "No asset can be read before Flutter is there",
    );
  });
}
