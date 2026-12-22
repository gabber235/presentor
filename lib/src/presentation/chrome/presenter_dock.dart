import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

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
  Timer? _hide;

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
      if (!mounted || _hovered || widget.pinned) return;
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
              padding: const EdgeInsets.only(bottom: 24),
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
                      child: widget.dock,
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

/// A square button of the [PresenterDock] with an [icon] and the [keyLabel]
/// of the key that does the same, blue while [active].
class DockButton extends StatelessWidget {
  /// Creates a dock button.
  const DockButton({
    required this.icon,
    required this.label,
    required this.keyLabel,
    required this.onPressed,
    this.active = false,
    super.key,
  });

  /// The icon on the button.
  final IconData icon;

  /// What the button does, for screen readers and the tooltip.
  final String label;

  /// The key that does the same, shown under the icon.
  final String keyLabel;

  /// Called when the button is pressed, or null for one that cannot be.
  final VoidCallback? onPressed;

  /// Whether what the button toggles is on.
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: active,
      label: label,
      child: Tooltip(
        message: "$label ($keyLabel)",
        excludeFromSemantics: true,
        textStyle: 13.0.chrome(),
        decoration: BoxDecoration(
          color: ChromeColors.raised,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Material(
          color: active ? ChromeColors.accent : Colors.transparent,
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
                  Positioned(
                    right: 5,
                    bottom: 3,
                    child: Text(
                      keyLabel,
                      style: 10.0.chrome(
                        weight: 600,
                        color: active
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

/// A thin upright line between groups of [DockButton]s.
class DockSeparator extends StatelessWidget {
  /// Creates a separator.
  const DockSeparator({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 28,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: ChromeColors.line,
  );
}
