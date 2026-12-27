import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

/// Makes a drawing pressable without giving its tap, Space or Enter to the
/// slide. Page Up and Page Down still move the talk. Give the button room
/// for a target of at least 48 by 48 logical pixels.
///
/// ```dart
/// SlideButton(
///   label: "Play the recording",
///   onTap: play,
///   focusBorder: const CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
///   child: const Icon(Icons.play_arrow),
/// )
/// ```
class SlideButton extends StatefulWidget {
  /// Wraps [child] or places a transparent target over an existing drawing.
  const SlideButton({
    required this.label,
    required this.onTap,
    this.child,
    this.focusBorder,
    this.focusNode,
    this.onFocusChange,
    super.key,
  });

  /// What a screen reader announces in place of the drawing.
  final String label;

  /// Called once per press. A null callback disables the button.
  final VoidCallback? onTap;

  /// The drawing, optionally with its own drag or long press gestures.
  final Widget? child;

  /// The outline drawn over the button while it has focus.
  final OutlinedBorder? focusBorder;

  /// An optional node for requesting focus from the slide.
  final FocusNode? focusNode;

  /// Called when the button gains or loses focus.
  final ValueChanged<bool>? onFocusChange;

  @override
  State<SlideButton> createState() => _SlideButtonState();
}

class _SlideButtonState extends State<SlideButton> {
  bool _focused = false;

  KeyEventResult _press(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.space &&
        event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) widget.onTap?.call();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onTap,
      child: Focus(
        focusNode: widget.focusNode,
        canRequestFocus: enabled,
        onKeyEvent: _press,
        onFocusChange: (value) {
          setState(() => _focused = value);
          widget.onFocusChange?.call(value);
        },
        child: ExcludeSemantics(
          child: MouseRegion(
            cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap ?? () {},
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: _focused && enabled
                      ? ShapeDecoration(
                          shape:
                              widget.focusBorder ??
                              RoundedRectangleBorder(
                                side: BorderSide(
                                  color: Theme.of(context).colorScheme.primary,
                                  width: 3,
                                ),
                              ),
                        )
                      : const BoxDecoration(),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
