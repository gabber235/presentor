import "package:flutter/widgets.dart";

/// The colours of the controls in Presentor Studio, for a control or a
/// handle a talk draws itself.
abstract final class StudioColors {
  /// What is in hand, chosen or changed.
  static const accent = Color(0xFFC4B8FF);

  /// The fill of a field.
  static const field = Color(0xFF2C303A);

  /// What is wrong with a value.
  static const problem = Color(0xFFFFBF78);

  /// The surface of a control that stands out of its field.
  static const raised = Color(0xFF464A58);
}
