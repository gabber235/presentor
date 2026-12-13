import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

/// The banner's tests look at real frames, so they draw with the real fonts.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  await testMain();
}
