import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Keeps the keys of the presentation out of the way while a text field in
/// [child] is being edited.
///
/// Text and editing keys then reach only the field, so typing a B blanks
/// nothing and answers no question. Page Up and Page Down still move the
/// presentation, since a clicker sends them, and Escape leaves the field
/// without doing anything else. While nothing is edited every key passes.
class TypingGuard extends StatelessWidget {
  /// Guards the text fields in [child].
  const TypingGuard({required this.child, super.key});

  /// What may hold text fields.
  final Widget child;

  static bool get _isEditing {
    final context = FocusManager.instance.primaryFocus?.context;
    final field = context?.findAncestorStateOfType<EditableTextState>();
    return field != null && !field.widget.readOnly;
  }

  KeyEventResult _onClickerKey(BuildContext context, KeyEvent event) {
    if (!_isEditing) return KeyEventResult.ignored;
    final intent = switch (event.logicalKey) {
      LogicalKeyboardKey.pageDown => const NextStage(),
      LogicalKeyboardKey.pageUp => const PreviousStage(),
      _ => null,
    };
    if (intent == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) Actions.maybeInvoke(context, intent);
    return KeyEventResult.handled;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_isEditing) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.skipRemainingHandlers;
    }
    if (event is KeyDownEvent) FocusManager.instance.primaryFocus?.unfocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: DefaultTextEditingShortcuts(
        child: Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.tab): NextFocusIntent(),
            SingleActivator(LogicalKeyboardKey.tab, shift: true):
                PreviousFocusIntent(),
          },
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: (_, event) => _onClickerKey(context, event),
            child: child,
          ),
        ),
      ),
    );
  }
}
