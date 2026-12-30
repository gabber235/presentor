part of "studio_export.dart";

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF393552) : const Color(0xFF13161C),
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? const Color(0xFF746AAB) : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            style: 13.0.chrome(
              weight: selected ? 600 : 500,
              color: selected ? const Color(0xFFE0DBFF) : ChromeColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.destructive = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool primary;
  final bool destructive;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final background = disabled
        ? const Color(0xFF232730)
        : destructive
        ? ChromeColors.ink.withValues(alpha: 0.85)
        : primary
        ? const Color(0xFFB9AFFF)
        : StudioColors.field;
    final foreground = disabled
        ? ChromeColors.muted
        : primary && !destructive
        ? const Color(0xFF14171D)
        : ChromeColors.text;
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: foreground),
                const SizedBox(width: 6),
              ],
              Text(label, style: 13.0.chrome(weight: 600, color: foreground)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A line that says something without asking for it to be read, and leads to
/// more on a press.
class _QuietLine extends StatelessWidget {
  const _QuietLine({required this.text, required this.onTap, super.key});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                text,
                textWidthBasis: TextWidthBasis.longestLine,
                style: 12.0.chrome(color: ChromeColors.muted),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: ChromeColors.muted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.text,
    this.action,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: 13.0.chrome())),
            if (action case final action?) ...[
              const SizedBox(width: 10),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailsDisclosure extends StatelessWidget {
  const _DetailsDisclosure({
    required this.toggleKey,
    required this.label,
    required this.expanded,
    required this.onToggle,
    required this.text,
    required this.onCopy,
    this.copied = false,
  });

  final Key toggleKey;
  final String label;
  final bool expanded;
  final VoidCallback onToggle;
  final String text;
  final VoidCallback onCopy;
  final bool copied;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF14171D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ChromeColors.line.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: toggleKey,
            borderRadius: BorderRadius.circular(8),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 17,
                    color: ChromeColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(label, style: 12.0.chrome(weight: 600)),
                  const Spacer(),
                  if (expanded)
                    TextButton(
                      onPressed: onCopy,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        copied ? "Copied" : "Copy",
                        style: 12.0.chrome(color: StudioColors.accent),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (expanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: SelectableText(
                  text,
                  style: 12.0
                      .chrome(color: ChromeColors.muted)
                      .copyWith(fontFamily: "JetBrainsMono"),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
