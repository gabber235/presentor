import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// A [Text] that shows the number in [signal], with [fractionDigits] digits
/// after the decimal point, or as [format] writes it.
///
/// Tweening a `Signal<double>` makes it count:
/// `yield* ref(score(128, 1.seconds))` counts from the current value to 128.
class SignaledNumber extends ConsumerWidget {
  /// Creates a number that follows [signal].
  const SignaledNumber(
    this.signal, {
    this.fractionDigits = 0,
    this.format,
    this.style,
    this.textAlign,
    super.key,
  });

  /// The number shown.
  final Signal<num> signal;

  /// How many digits are shown after the decimal point.
  final int fractionDigits;

  /// Writes the number, for example with a unit: `(n) => "${n.round()} %"`.
  final String Function(num value)? format;

  /// The style of the text.
  final TextStyle? style;

  /// How the text is aligned.
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(signal);
    return Text(
      format?.call(value) ?? value.toStringAsFixed(fractionDigits),
      style: style,
      textAlign: textAlign,
    );
  }
}
