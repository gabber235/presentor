import "dart:io";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";

/// Compares golden images only on Linux, where CI draws them.
///
/// Text and shapes are rasterized a little differently on macOS and
/// Windows, so a golden written on one system fails on another. On those
/// systems this skips every comparison with a single notice and refuses to
/// write goldens, so CI on Linux stays the only source of truth.
///
/// Call it once from `flutter_test_config.dart`, before the tests run.
/// [howToRedraw] tells whoever tries to write goldens elsewhere how this
/// project redraws them, such as a CI label or a script.
void compareGoldensOnLinuxOnly({
  String howToRedraw = "Redraw them on Linux, for example in CI.",
}) {
  if (Platform.isLinux) return;
  goldenFileComparator = _SkippingComparator(goldenFileComparator, howToRedraw);
}

class _SkippingComparator extends GoldenFileComparator {
  _SkippingComparator(this._delegate, this._howToRedraw);

  final GoldenFileComparator _delegate;
  final String _howToRedraw;
  static var _noticed = false;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    if (!_noticed) {
      _noticed = true;
      debugPrint(
        "Golden images are only compared on Linux, so this run skips them. "
        "CI compares them on every push.",
      );
    }
    return true;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) {
    throw FlutterError(
      "Golden images are drawn on Linux only, so $golden was not written. "
      "$_howToRedraw",
    );
  }

  @override
  Uri getTestUri(Uri key, int? version) => _delegate.getTestUri(key, version);
}
