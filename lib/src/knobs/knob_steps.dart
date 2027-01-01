import "dart:math";

/// The steps a number is dragged in.
extension KnobSteps on double {
  /// The step that suits a number that goes over a span as wide as this, a
  /// hundredth to a thousandth of it.
  double get knobStep =>
      this <= 0 ? 0.1 : _tens((log(this) / ln10).floor() - 2);

  /// This number on the nearest multiple of [step].
  double inKnobSteps(double step) => double.parse(
    ((this / step).round() * step).toStringAsFixed(step._decimals),
  );

  static double _tens(int power) => pow(10, power).toDouble();

  /// How many decimals it takes to write this step.
  int get _decimals {
    for (var decimals = 0; decimals < 12; decimals++) {
      final whole = this * _tens(decimals);
      if ((whole - whole.roundToDouble()).abs() < whole.abs() * 1e-9) {
        return decimals;
      }
    }
    return 12;
  }
}
