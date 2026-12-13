import "dart:async";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

/// The banner's tests look at real frames, so they draw with the real fonts.
/// The banner asks for its own fonts by their package name, which this
/// package's own manifest lists without, so they are loaded under it too.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  for (final (family, asset) in [
    (
      "Fraunces",
      "fonts/Fraunces/Fraunces-VariableFont_SOFT,WONK,opsz,wght.ttf",
    ),
    ("Unbounded", "fonts/Unbounded/Unbounded-VariableFont_wght.ttf"),
  ]) {
    await (FontLoader(
      "packages/presentor_banner/$family",
    )..addFont(rootBundle.load(asset))).load();
  }
  await testMain();
}
