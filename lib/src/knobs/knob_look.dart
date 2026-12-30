import "package:flutter/widgets.dart";

/// The look of the controls that change a knob.
abstract final class KnobLook {
  /// What is in hand, chosen or changed.
  static const accent = Color(0xFFC4B8FF);

  /// The fill of a field.
  static const field = Color(0xFF2C303A);

  /// What is wrong with a value.
  static const problem = Color(0xFFFFBF78);

  /// The surface of a control that stands out of its field.
  static const raised = Color(0xFF464A58);
}
