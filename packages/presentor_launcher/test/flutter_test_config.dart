import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  compareGoldensOnLinuxOnly();
  await testMain();
}
