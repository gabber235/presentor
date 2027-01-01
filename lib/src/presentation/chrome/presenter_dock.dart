import "dart:async";
import "dart:ui" show PointerDeviceKind;

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/browser.dart";

/// Shows [dock] at the bottom center of [child] while the presenter reaches
/// for it, and hides it again so the audience sees a clean slide.
///
/// The dock slides up when a mouse moves near the bottom edge or a finger,
/// pen or mouse touches down there, and hides [hideAfter] after the last
/// such moment, unless the mouse rests on the dock or [pinned] is set. A
/// change of [flash] shows it for a moment too, for example to show which
/// tool a key just picked. While hidden it lets every touch through.
class PresenterDock extends StatefulWidget {
  /// Creates a dock that shows [dock] over [child].
  const PresenterDock({
    required this.dock,
    required this.child,
    this.pinned = false,
    this.showInitially = false,
    this.flash,
    this.hideAfter = const Duration(milliseconds: 2500),
    super.key,
  });

  /// The dock's content, usually [DockButton]s.
  final Widget dock;

  /// What the dock floats over, usually the slides.
  final Widget child;

  /// Keeps the dock shown, for example while a slide number is typed.
  final bool pinned;

  /// Shows the dock for [hideAfter] when it first appears.
  final bool showInitially;

  /// Shows the dock for a moment each time it changes.
  final Object? flash;

  /// How long after the last pointer moment near the bottom edge the dock hides.
  final Duration hideAfter;

  /// How close to the bottom edge the pointer reveals the dock, in logical
  /// pixels.
  static const revealDistance = 120.0;

  @override
  State<PresenterDock> createState() => _PresenterDockState();
}

class _PresenterDockState extends State<PresenterDock> {
  var _shown = false;
  var _hovered = false;
  var _overFlyout = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _shown = widget.showInitially;
    if (_shown) _scheduleHide();
  }

  @override
  void didUpdateWidget(PresenterDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flash != widget.flash) _reveal();
    if (oldWidget.pinned && !widget.pinned) _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _reveal() {
    if (!_shown) setState(() => _shown = true);
    _scheduleHide();
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(widget.hideAfter, () {
      if (!mounted || _hovered || _overFlyout || widget.pinned) return;
      setState(() => _shown = false);
    });
  }

  void _onPointer(PointerEvent event) {
    final height = context.size?.height;
    if (height == null) return;
    if (event.localPosition.dy < height - PresenterDock.revealDistance) return;
    _reveal();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown || widget.pinned;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointer,
      onPointerHover: _onPointer,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                12,
                12,
                24 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: IgnorePointer(
                ignoring: !shown,
                child: MouseRegion(
                  onEnter: (_) => _hovered = true,
                  onExit: (_) {
                    _hovered = false;
                    _scheduleHide();
                  },
                  child: AnimatedSlide(
                    offset: shown ? Offset.zero : const Offset(0, 0.4),
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: AnimatedOpacity(
                      key: const ValueKey("presenter_dock"),
                      opacity: shown ? 1 : 0,
                      duration: duration,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: () {},
                        child: widget.dock,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens [panel] directly above a dock control while the pointer is over
/// either of them. A tap also opens it for touch screens.
class DockFlyout extends StatefulWidget {
  /// Anchors [panel] to [child] without taking more space in the dock.
  const DockFlyout({required this.child, required this.panel, super.key});

  /// The button that stays in the dock.
  final Widget child;

  /// The controls to show, or null while they are switched off.
  final Widget? panel;

  @override
  State<DockFlyout> createState() => _DockFlyoutState();
}

class _DockFlyoutState extends State<DockFlyout> {
  final _portal = OverlayPortalController();
  Timer? _close;
  _PresenterDockState? _dock;
  bool _anchor = false;
  bool _keyboard = false;
  bool _inside = false;
  bool _dragging = false;

  void _open() {
    _close?.cancel();
    if (!_portal.isShowing) _portal.show();
  }

  void _hold() {
    _open();
    _dock = context.findAncestorStateOfType<_PresenterDockState>();
    _dock?._overFlyout = true;
  }

  void _leave({bool touch = false}) {
    if (_dragging || _keyboard) return;
    _close?.cancel();
    _close = Timer(touch ? 2.seconds : 140.ms, () {
      _releaseDock();
      _portal.hide();
    });
  }

  void _endDrag(PointerEvent event) {
    _dragging = false;
    if (!_inside) _leave(touch: event.kind == PointerDeviceKind.touch);
  }

  void _releaseDock() {
    final dock = _dock;
    _dock = null;
    if (dock == null || !dock.mounted) return;
    dock
      .._overFlyout = false
      .._scheduleHide();
  }

  @override
  void didUpdateWidget(DockFlyout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panel != null && widget.panel == null) {
      _dragging = false;
      _inside = false;
      _keyboard = false;
      _close?.cancel();
      _releaseDock();
      if (!_anchor) _leave();
    }
  }

  @override
  void dispose() {
    _close?.cancel();
    _releaseDock();
    super.dispose();
  }

  void _focusChanged(bool focused) {
    if (!focused) {
      _keyboard = false;
      if (!_anchor && !_inside) _leave();
      return;
    }
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional ||
        _anchor ||
        _inside ||
        widget.panel == null) {
      return;
    }
    _keyboard = true;
    _hold();
    _dock?._reveal();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !_portal.isShowing ||
        widget.panel == null) {
      return KeyEventResult.ignored;
    }
    _close?.cancel();
    _keyboard = false;
    _inside = false;
    _dragging = false;
    _releaseDock();
    _portal.hide();
    node.unfocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onFocusChange: _focusChanged,
    onKeyEvent: _key,
    child: OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, info) {
        final panel = widget.panel;
        if (panel == null) return const SizedBox.shrink();
        final anchor = MatrixUtils.transformPoint(
          info.childPaintTransform,
          info.childSize.topCenter(Offset.zero),
        );
        return CustomSingleChildLayout(
          delegate: _AboveButton(anchor),
          child: MouseRegion(
            hitTestBehavior: HitTestBehavior.opaque,
            onEnter: (_) {
              _inside = true;
              _hold();
            },
            onExit: (_) {
              _inside = false;
              _leave();
            },
            child: Listener(
              onPointerDown: (_) {
                _dragging = true;
                _hold();
              },
              onPointerUp: _endDrag,
              onPointerCancel: _endDrag,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: ChromeSurface(
                  child: SingleChildScrollView(child: panel),
                ),
              ),
            ),
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) {
          _anchor = true;
          _open();
        },
        onExit: (_) {
          _anchor = false;
          _leave();
        },
        child: Listener(
          onPointerDown: (event) {
            if (event.kind != PointerDeviceKind.touch) return;
            _open();
            _leave(touch: true);
          },
          child: widget.child,
        ),
      ),
    ),
  );
}

class _AboveButton extends SingleChildLayoutDelegate {
  const _AboveButton(this.anchor);
  final Offset anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth,
        maxHeight: anchor.dy.clamp(0, constraints.maxHeight),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (anchor.dx - childSize.width / 2).clamp(0, size.width - childSize.width),
    anchor.dy - childSize.height,
  );

  @override
  bool shouldRelayout(_AboveButton oldDelegate) => oldDelegate.anchor != anchor;
}

/// A square button of the [PresenterDock] with an [icon] and the [keyLabel]
/// of the key that does the same, blue while [active].
class DockButton extends StatelessWidget {
  /// Creates a dock button.
  const DockButton({
    required this.icon,
    required this.label,
    required this.keyLabel,
    required this.onPressed,
    this.active,
    super.key,
  });

  /// The icon on the button.
  final IconData icon;

  /// What the button does, for screen readers and the tooltip.
  final String label;

  /// The key that does the same, shown under the icon where there may be a
  /// keyboard.
  final String keyLabel;

  /// Called when the button is pressed, or null for one that cannot be.
  final VoidCallback? onPressed;

  /// Whether what the button toggles is on.
  final bool? active;

  bool get _showsKey =>
      keyLabel.isNotEmpty && !(browserTab?.isTouchOnly ?? false);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: active,
      label: label,
      child: Tooltip(
        message: _showsKey ? "$label ($keyLabel)" : label,
        excludeFromSemantics: true,
        textStyle: 13.0.chrome(),
        decoration: BoxDecoration(
          color: ChromeColors.raised,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Material(
          color: (active ?? false) ? ChromeColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(11),
            hoverColor: ChromeColors.raised,
            child: SizedBox.square(
              dimension: 48,
              child: Stack(
                children: [
                  Center(
                    child: Icon(
                      icon,
                      size: 24,
                      color: onPressed == null
                          ? ChromeColors.line
                          : ChromeColors.text,
                    ),
                  ),
                  if (_showsKey)
                    Positioned(
                      right: 5,
                      bottom: 3,
                      child: Text(
                        keyLabel,
                        style: 10.0.chrome(
                          weight: 600,
                          color: (active ?? false)
                              ? const Color(0xFFCFE5FF)
                              : ChromeColors.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin upright line between groups of [DockButton]s, left out on a screen
/// too narrow to keep the groups on one row.
class DockSeparator extends StatelessWidget {
  /// Creates a separator.
  const DockSeparator({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.widthOf(context) < 600) return const SizedBox.shrink();
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: ChromeColors.line,
    );
  }
}
