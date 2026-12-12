import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

/// Core's unit tests measure text in the test font, so only the golden
/// tests load the bundled fonts, each with `setUpAll(loadAppFonts)`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  compareGoldensOnLinuxOnly(howToRedraw: _howToRedraw);
  await testMain();
}

/// How this repository redraws golden images.
const _howToRedraw =
    "Add the \"update goldens\" label to the pull request, or run the "
    "goldens command, to redraw them on CI.";
