import "package:material_ui/material_ui.dart";

/// Lays out [child] on a fixed [designSize] canvas that is scaled to fit the
/// available space and letterboxed with [letterboxColor].
///
/// Returns [child] unchanged when [designSize] is `null`.
class DesignCanvas extends StatelessWidget {
  /// Creates a canvas that lays [child] out at [designSize] and scales it to fit.
  const DesignCanvas({
    required this.designSize,
    required this.child,
    this.letterboxColor = Colors.black,
    super.key,
  });

  /// The size [child] is laid out at, or `null` to use the available size as is.
  final Size? designSize;

  /// The color of the bars beside or around the scaled canvas.
  final Color letterboxColor;

  /// What is laid out on the canvas.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final designSize = this.designSize;
    if (designSize == null) return child;

    return ColoredBox(
      color: letterboxColor,
      child: Center(
        child: FittedBox(
          child: SizedBox.fromSize(
            size: designSize,
            child: ClipRect(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(size: designSize),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
