import "dart:math" as math;

import "package:flutter/widgets.dart";

/// A whole number whose digits roll like the counter of an old car as
/// [value] changes: a digit slides out at the top while the next one comes
/// in from below, and it takes its neighbour along as it passes nine.
///
/// It stands still on the nearest whole number, so a [value] that rests
/// near one never shows half a digit. The digits keep the width of a zero,
/// so give it a [style] with digits of one width, such as
/// `context.slide.numbers`.
///
/// ```dart
/// RollingNumber(ref.watch(year), style: context.slide.numbers)
/// ```
class RollingNumber extends StatelessWidget {
  /// Shows [value], which may not be negative.
  const RollingNumber(this.value, {this.style, super.key})
    : assert(value >= 0, "A rolling number counts from zero up");

  /// The number to show; between two whole numbers its digits are turning.
  final double value;

  /// The style of the digits.
  final TextStyle? style;

  static const _still = 0.25;

  @override
  Widget build(BuildContext context) {
    final whole = value.floor();
    final share = ((value - whole - _still) / (1 - 2 * _still)).clamp(0.0, 1.0);
    final turn = Curves.easeInOut.transform(share);
    final digits = "${turn == 0 ? whole : whole + 1}".length;
    return Semantics(
      label: "${value.round()}",
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var place = digits - 1; place >= 0; place--)
              _digit(whole, math.pow(10, place).toInt(), turn),
          ],
        ),
      ),
    );
  }

  Widget _digit(int whole, int place, double turn) {
    final before = whole ~/ place;
    final after = (whole + 1) ~/ place;
    if (turn == 0 || before == after) {
      return Text("${before % 10}", style: style);
    }
    if (turn == 1) return Text("${after % 10}", style: style);
    return ClipRect(
      child: Stack(
        children: [
          Visibility.maintain(visible: false, child: Text("0", style: style)),
          if (before > 0 || place == 1) _sliding(before % 10, -turn),
          _sliding(after % 10, 1 - turn),
        ],
      ),
    );
  }

  Widget _sliding(int digit, double offset) => FractionalTranslation(
    translation: Offset(0, offset),
    child: Opacity(
      opacity: 1 - offset.abs(),
      child: Text("$digit", style: style),
    ),
  );
}
