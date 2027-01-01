import "dart:ui";

import "package:flutter_test/flutter_test.dart";

/// Gives a test a view of the size of what it draws.
extension ViewSize on WidgetTester {
  /// Makes the view [size] big, at one pixel for each unit, until the test
  /// ends.
  void sizeView(Size size) {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
  }
}
