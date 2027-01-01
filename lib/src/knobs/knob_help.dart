import "package:material_ui/material_ui.dart";

/// Explains [child] with [text]: as soon as something in it has the focus, and
/// after a moment under the pointer. It lies over what is above [child], so
/// nothing moves and the whole of [child] stays in sight.
class KnobHelp extends StatefulWidget {
  /// Creates the help [text] of [child].
  const KnobHelp(this.text, {required this.child, super.key});

  /// What it says.
  final String text;

  /// What it is about.
  final Widget child;

  @override
  State<KnobHelp> createState() => _KnobHelpState();
}

class _KnobHelpState extends State<KnobHelp> {
  static const _gap = 4.0;
  static const _margin = 8.0;

  final _tip = GlobalKey<TooltipState>();
  bool _isFocused = false;

  /// Waits for the frame after, since the help of the field that had the focus
  /// goes away in this one.
  void _focus(bool isFocused) {
    _isFocused = isFocused;
    if (!isFocused) {
      Tooltip.dismissAllToolTips();
      return;
    }
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && _isFocused) _tip.currentState?.ensureTooltipVisible();
      })
      ..ensureVisualUpdate();
  }

  Offset _place(TooltipPositionContext context) {
    final TooltipPositionContext(:target, :targetSize, :tooltipSize) = context;
    final above = target.dy - targetSize.height / 2 - _gap - tooltipSize.height;
    final most = context.overlaySize.width - tooltipSize.width - _margin;
    return Offset(
      (target.dx - targetSize.width / 2).clamp(
        _margin,
        most < _margin ? _margin : most,
      ),
      above < _margin ? target.dy + targetSize.height / 2 + _gap : above,
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: _focus,
    child: Tooltip(
      key: _tip,
      message: widget.text,
      constraints: const BoxConstraints(maxWidth: 260),
      positionDelegate: _place,
      child: widget.child,
    ),
  );
}
