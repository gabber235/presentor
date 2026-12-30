import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A switch in the studio with its name before it, pressed anywhere on its
/// line.
class StudioSwitch extends StatelessWidget {
  /// Creates the switch called [label], which cannot be used without
  /// [onChanged].
  const StudioSwitch({
    required this.label,
    required this.on,
    required this.onChanged,
    super.key,
  });

  /// What it turns on.
  final String label;

  /// Whether it is on.
  final bool on;

  /// Turns it on or off.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return InkWell(
      canRequestFocus: false,
      borderRadius: BorderRadius.circular(6),
      onTap: onChanged == null ? null : () => onChanged(!on),
      child: Opacity(
        opacity: onChanged == null ? 0.5 : 1,
        child: Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(label, style: 13.0.chrome(weight: 500)),
              ),
            ),
            ExcludeFocus(
              child: IgnorePointer(
                child: KnobSwitch(
                  KnobEdit(
                    label: label,
                    value: () => on,
                    original: () => on,
                    onChange: onChanged ?? (_) {},
                    onDone: () {},
                    onCancel: () {},
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
