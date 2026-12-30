import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slider for a number from [min] to [max]. The arrow keys move it by one
/// [step], and by ten with Shift.
class KnobSlider extends StatefulWidget {
  /// Creates the slider of [edit].
  const KnobSlider(
    this.edit, {
    required this.min,
    required this.max,
    this.step,
    this.show,
    super.key,
  });

  /// The number to change.
  final KnobEdit<double> edit;

  /// The least it can be.
  final double min;

  /// The most it can be.
  final double max;

  /// How far one step goes, or null for one that suits the limits.
  final double? step;

  /// The number in words, for a screen reader.
  final String Function(double value)? show;

  @override
  State<KnobSlider> createState() => _KnobSliderState();
}

class _KnobSliderState extends State<KnobSlider> {
  bool _dragged = false;

  double get _step => widget.step ?? (widget.max - widget.min).knobStep;

  double _near(double value) =>
      value.inKnobSteps(_step).clamp(widget.min, widget.max);

  void _drop(double value) {
    _dragged = false;
    widget.edit.done();
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.edit;
    return KnobKeys(
      edit,
      move: (value, by) => _near(value + (by.dx - by.dy) * _step),
      child: ExcludeFocus(
        child: SliderTheme(
          data: const SliderThemeData(
            trackHeight: 3,
            activeTrackColor: KnobLook.accent,
            inactiveTrackColor: KnobLook.raised,
            thumbColor: KnobLook.accent,
            overlayColor: Color(0x22C4B8FF),
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6.5),
            overlayShape: RoundSliderOverlayShape(overlayRadius: 13),
            trackShape: RoundedRectSliderTrackShape(),
          ),
          child: Semantics(
            label: edit.label,
            child: Slider(
              min: widget.min,
              max: widget.max,
              value: edit.value.clamp(widget.min, widget.max),
              semanticFormatterCallback: widget.show,
              onChangeStart: (_) => _dragged = true,
              onChanged: (value) =>
                  _dragged ? edit.change(_near(value)) : edit.set(_near(value)),
              onChangeEnd: _drop,
            ),
          ),
        ),
      ),
    );
  }
}

/// A field for a number, with a [KnobSlider] before it where it has both
/// limits and there is room.
class KnobNumber extends StatelessWidget {
  /// Creates the control of [edit].
  const KnobNumber(
    this.edit, {
    required this.show,
    required this.read,
    this.min,
    this.max,
    this.step,
    super.key,
  });

  /// The number to change.
  final KnobEdit<double> edit;

  /// The number as text.
  final String Function(double value) show;

  /// The number of a text; throws a [FormatException] when there is none or
  /// it is outside the limits.
  final double Function(String text) read;

  /// The least it can be, or null.
  final double? min;

  /// The most it can be, or null.
  final double? max;

  /// How far one step of a drag or an arrow key goes, or null for a step
  /// that suits the limits.
  final double? step;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final (min, max) = (this.min, this.max);
      final limited = min != null && max != null && max > min;
      final step =
          this.step ?? (limited ? max - min : edit.value.abs()).knobStep;
      final slides = limited && box.maxWidth >= 170;
      final entry = KnobEntry<double>(
        edit,
        show: show,
        read: read,
        lead: slides ? null : "\u21c4",
        align: slides ? TextAlign.end : TextAlign.start,
        onStep: (value, steps) => (value + steps * step)
            .inKnobSteps(step)
            .clamp(min ?? double.negativeInfinity, max ?? double.infinity),
      );
      if (!slides) return entry;
      return Row(
        spacing: 4,
        children: [
          Expanded(
            child: KnobSlider(edit, min: min, max: max, step: step, show: show),
          ),
          SizedBox(width: 72, child: entry),
        ],
      );
    },
  );
}

/// Fields for a few measures on the slide, each with a letter before it, two
/// beside each other.
class KnobMeasures extends StatelessWidget {
  /// Creates a field for each of [parts].
  const KnobMeasures(this.parts, {this.least = const {}, super.key});

  /// The letter and the number of each field.
  final List<(String, KnobEdit<double>)> parts;

  /// The least the number of a letter can be.
  final Map<String, double> least;

  Widget _field((String, KnobEdit<double>) part) {
    final (lead, edit) = part;
    final kind = NumberKind(min: least[lead]);
    return Expanded(
      child: KnobEntry<double>(
        edit,
        lead: lead,
        show: kind.show,
        read: kind.load,
        onStep: (value, steps) =>
            max(least[lead] ?? double.negativeInfinity, value + steps),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    spacing: 6,
    children: [
      for (var index = 0; index < parts.length; index += 2)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            for (final part in parts.skip(index).take(2)) _field(part),
          ],
        ),
    ],
  );
}

/// The steps a number is dragged in.
extension KnobSteps on double {
  /// The step that suits a number that goes over a span as wide as this, a
  /// hundredth to a thousandth of it.
  double get knobStep =>
      this <= 0 ? 0.1 : pow(10, (log(this) / ln10).floor() - 2).toDouble();

  /// This number on the nearest multiple of [step].
  double inKnobSteps(double step) {
    final decimals = step >= 1 ? 0 : (-log(step) / ln10).ceil();
    return double.parse(
      ((this / step).round() * step).toStringAsFixed(decimals),
    );
  }
}
