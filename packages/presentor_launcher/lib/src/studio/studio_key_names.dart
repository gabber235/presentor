import "package:material_ui/material_ui.dart";

/// What the keyboard of this platform calls its modifier keys.
extension StudioKeyNames on BuildContext {
  bool get _isMac => Theme.of(this).platform == TargetPlatform.macOS;

  /// The key of the shortcuts.
  String get commandKey => _isMac ? "Cmd" : "Ctrl";

  /// The key that changes what a click or a scroll does.
  String get optionKey => _isMac ? "Option" : "Alt";
}
