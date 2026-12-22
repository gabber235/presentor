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
  Widget build(BuildContext context) => InkWell(
    canRequestFocus: false,
    borderRadius: BorderRadius.circular(6),
    onTap: onChanged == null ? null : () => onChanged!(!on),
    child: SizedBox(
      height: 30,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: 13.0.chrome(
                weight: 500,
                color: onChanged == null
                    ? const Color(0xFF6D7486)
                    : ChromeColors.text,
              ),
            ),
          ),
          ExcludeFocus(
            child: IgnorePointer(
              child: SizedBox(
                height: 22,
                child: FittedBox(
                  child: Switch(
                    value: on,
                    activeThumbColor: const Color(0xFF191C23),
                    activeTrackColor: const Color(0xFFC4B8FF),
                    onChanged: onChanged,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
