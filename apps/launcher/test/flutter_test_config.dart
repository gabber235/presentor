import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  compareGoldensOnLinuxOnly(howToRedraw: _howToRedraw);
  await testMain();
}

/// How this repository redraws golden images.
const _howToRedraw =
    "Add the \"update goldens\" label to the pull request, or run the "
    "goldens command, to redraw them on CI.";
