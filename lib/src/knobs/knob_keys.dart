import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// Lets the arrow keys change a value while [child] has the focus, which it
/// gets by a press or with Tab. A key that is held down is one step to undo.
class KnobKeys<T extends Object> extends StatefulWidget {
  /// Lets the arrow keys change [edit].
  const KnobKeys(
    this.edit, {
    required this.move,
    required this.child,
    this.focusNode,
    this.ring = true,
    super.key,
  });

  /// The value the keys change.
  final KnobEdit<T> edit;

  /// The value one press further: [by] is one to the right or down for an
  /// arrow key, and ten with Shift.
  final T Function(T value, Offset by) move;

  /// The focus of [child], or null for one of its own.
  final FocusNode? focusNode;

  /// Whether a line around [child] shows that it has the focus.
  final bool ring;

  /// What gets the focus.
  final Widget child;

  @override
  State<KnobKeys<T>> createState() => _KnobKeysState();
}

class _KnobKeysState<T extends Object> extends State<KnobKeys<T>> {
  final _own = FocusNode(debugLabel: "knob keys");
  bool _held = false;
  bool _ringed = false;

  FocusNode get _focus => widget.focusNode ?? _own;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _release() {
    if (!_held) return;
    _held = false;
    widget.edit.done();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final far = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => Offset(-far, 0),
      LogicalKeyboardKey.arrowRight => Offset(far, 0),
      LogicalKeyboardKey.arrowUp => Offset(0, -far),
      LogicalKeyboardKey.arrowDown => Offset(0, far),
      _ => null,
    };
    if (by == null) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _release();
      return KeyEventResult.handled;
    }
    _held = true;
    widget.edit.change(widget.move(widget.edit.value, by));
    return KeyEventResult.handled;
  }

  void _focused(bool focused) {
    if (!focused) _release();
    final ringed =
        focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (ringed != _ringed) setState(() => _ringed = ringed);
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    onKeyEvent: _onKey,
    onFocusChange: _focused,
    child: Listener(
      onPointerDown: (_) => _focus.requestFocus(),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: widget.ring && _ringed
                ? KnobLook.accent
                : const Color(0x00000000),
          ),
        ),
        child: widget.child,
      ),
    ),
  );
}
