import "package:material_ui/material_ui.dart";

/// Helpers on sizes for layouts that work in either direction.
extension SizeExtensions on Size {
  /// The size along [axis]: the width for horizontal, the height for vertical.
  double mainAxisSize(Axis axis) {
    return switch (axis) {
      Axis.horizontal => width,
      Axis.vertical => height,
    };
  }

  /// The size across [axis]: the height for horizontal, the width for vertical.
  double crossAxisSize(Axis axis) {
    return switch (axis) {
      Axis.horizontal => height,
      Axis.vertical => width,
    };
  }
}
