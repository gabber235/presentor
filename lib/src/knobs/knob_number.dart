import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/knobs/knob_edit.dart";
import "package:presentor/src/knobs/knob_steps.dart";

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

class _KnobSliderState extends State<KnobSlider> with HoldsEdit {
  @override
  KnobEdit<double> get edit => widget.edit;

  double get _step => widget.step ?? (widget.max - widget.min).knobStep;

  double _near(double value) =>
      value.inKnobSteps(_step).clamp(widget.min, widget.max);

  void _slide(double value) =>
      holds ? edit.change(_near(value)) : edit.set(_near(value));

  @override
  Widget build(BuildContext context) => KnobKeys(
    edit,
    move: (value, by) => _near(value + (by.dx - by.dy) * _step),
    child: ExcludeFocus(
      child: SliderTheme(
        data: const SliderThemeData(
          trackHeight: 3,
          activeTrackColor: StudioColors.accent,
          inactiveTrackColor: StudioColors.raised,
          thumbColor: StudioColors.accent,
          overlayColor: Color(0x22C4B8FF),
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6.5),
          overlayShape: RoundSliderOverlayShape(overlayRadius: 13),
          trackShape: RoundedRectSliderTrackShape(),
        ),
        child: MergeSemantics(
          child: Semantics(
            label: edit.spoken,
            child: Slider(
              min: widget.min,
              max: widget.max,
              value: edit.value.clamp(widget.min, widget.max),
              semanticFormatterCallback: widget.show,
              onChangeStart: (_) => hold(),
              onChanged: _slide,
              onChangeEnd: (_) => letGo(),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A field for a number from [min] to [max], with a [KnobSlider] before it
/// where it has both limits and there is room.
class KnobNumber extends StatelessWidget {
  /// Creates the control of [edit].
  const KnobNumber(
    this.edit, {
    this.min,
    this.max,
    this.step,
    this.unit,
    this.lead,
    this.show,
    this.read,
    super.key,
  });

  /// The number to change.
  final KnobEdit<double> edit;

  /// The least it can be, or null.
  final double? min;

  /// The most it can be, or null.
  final double? max;

  /// How far one step of a drag or an arrow key goes, or null for a step
  /// that suits the limits, or else the number itself.
  final double? step;

  /// What stands behind the number, such as `°`.
  final String? unit;

  /// A letter or two at the start of the field, such as X, for a number
  /// among others without a name over it.
  final String? lead;

  /// The number as text, or null to write it with its [unit].
  final String Function(double value)? show;

  /// The number of a text, or null to read what the number is written as.
  /// Throws a [FormatException] when there is none or it is outside the
  /// limits.
  final double Function(String text)? read;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final (min, max) = (this.min, this.max);
      final limited = min != null && max != null && max > min;
      final step =
          this.step ?? (limited ? max - min : edit.value.abs()).knobStep;
      final kind = NumberKind(min: min, max: max, step: this.step, unit: unit);
      final show = this.show ?? kind.show;
      final slides = limited && box.maxWidth >= 170;
      final entry = KnobEntry<double>(
        edit,
        show: show,
        read: read ?? kind.load,
        lead: slides ? lead : lead ?? "\u21c4",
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
