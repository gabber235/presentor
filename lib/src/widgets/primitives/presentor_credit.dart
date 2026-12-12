import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Whether the [PresentorCredit] shows below it.
///
/// A [Deck] places one around its slides with [Deck.credit], so turning the
/// credit off is `Deck(credit: false)`. Without a scope the credit shows.
class PresentorCreditScope extends InheritedWidget {
  /// Shows the credit below this scope when [enabled].
  const PresentorCreditScope({
    required this.enabled,
    required super.child,
    super.key,
  });

  /// Whether the credit shows.
  final bool enabled;

  /// Whether the credit shows at [context]: true unless a scope above turns
  /// it off.
  static bool enabledAt(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PresentorCreditScope>()
          ?.enabled ??
      true;

  @override
  bool updateShouldNotify(PresentorCreditScope oldWidget) =>
      enabled != oldWidget.enabled;
}

/// A small "Made with Presentor" line with the project mark, in the muted
/// text colour, so people who see a deck know which tool made it.
///
/// [ClosingSlide] shows it at its bottom edge and the last page of a handout
/// carries it. It draws nothing when a [PresentorCreditScope] above turns
/// the credit off, as `Deck(credit: false)` does. Sizes are canvas units of
/// a 1920 by 1080 slide.
class PresentorCredit extends StatelessWidget {
  /// Creates the credit line.
  const PresentorCredit({super.key});

  /// The words of the credit.
  static const text = "Made with Presentor";

  /// The room between the credit and the bottom edge of the slide, which
  /// centres it on the row of the [SlideFooter].
  static const bottomInset = 33.0;

  @override
  Widget build(BuildContext context) {
    if (!PresentorCreditScope.enabledAt(context)) {
      return const SizedBox.shrink();
    }
    final tokens = context.slide;
    final style = tokens.small.copyWith(
      fontSize: 18,
      height: 1,
      color: tokens.muted.withValues(alpha: 0.8),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          const SizedBox.square(
            dimension: 22,
            child: CustomPaint(painter: _PresentorMarkPainter()),
          ),
          Text(text, style: style),
        ],
      ),
    );
  }
}

/// Paints the Presentor project mark, `assets/brand/favicon.svg`, on its
/// 100 by 100 grid scaled to the size given.
class _PresentorMarkPainter extends CustomPainter {
  const _PresentorMarkPainter();

  static const _violet = Color(0xFF8B5CF6);
  static const _blue = Color(0xFF3A5BFF);
  static const _paper = Color(0xFFF6F7FB);
  static const _green = Color(0xFF12B886);
  static const _sun = Color(0xFFFFB627);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100);
    Paint fill(Color color, [double opacity = 1]) =>
        Paint()..color = color.withValues(alpha: opacity);
    RRect rounded(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    void rotated(double degrees, Offset center, VoidCallback draw) {
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(degrees * math.pi / 180)
        ..translate(-center.dx, -center.dy);
      draw();
      canvas.restore();
    }

    canvas
      ..drawRRect(rounded(4, 13, 70, 54, 11), fill(_violet))
      ..drawRRect(rounded(14, 27, 74, 58, 11), fill(_paper))
      ..drawRRect(
        rounded(14, 27, 74, 58, 11),
        Paint()
          ..color = _blue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5,
      )
      ..save()
      ..clipRRect(rounded(17.25, 30.25, 67.5, 51.5, 7.75));
    rotated(
      -20,
      const Offset(27, 63),
      () => canvas.drawRRect(rounded(18, 54, 18, 18, 4.5), fill(_green, 0.34)),
    );
    canvas
      ..drawCircle(const Offset(59, 49), 10, fill(_sun, 0.26))
      ..drawCircle(const Offset(69, 39), 13, fill(_sun, 0.52))
      ..restore();
    rotated(
      -9,
      const Offset(39, 59),
      () => canvas.drawRRect(rounded(28, 48, 22, 22, 5.5), fill(_green)),
    );
    canvas
      ..drawCircle(const Offset(80, 29), 16.5, fill(_sun))
      ..restore();
  }

  @override
  bool shouldRepaint(_PresentorMarkPainter oldDelegate) => false;
}
