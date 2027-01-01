import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/knobs/knob_steps.dart";

/// What a [Knob] holds: how its value is saved, what Studio offers to change
/// it with, and what there is to drag on the slide, if anything.
///
/// The ready kinds are numbers ([NumberKind], [IntegerKind]), a switch
/// ([ToggleKind]), a time ([DurationKind]), a choice ([ChoiceKind]), a text
/// ([TextKind]), a colour ([ColorKind]), a place ([PositionKind]), a box
/// ([BoxKind]) and rows of them ([RowsKind]). A talk makes its own for a
/// value of its own, such as a sun with a direction and a strength, usually
/// from the controls of the ready kinds:
///
/// ```dart
/// class SunKind extends KnobKind<Sun> {
///   const SunKind();
///
///   @override
///   Sun load(Object saved) => switch (saved) {
///     {"x": final num x, "y": final num y, "strength": final num strength} =>
///       Sun(Offset(x.toDouble(), y.toDouble()), strength.toDouble()),
///     _ => throw const FormatException("A sun has a place and a strength"),
///   };
///
///   @override
///   Object save(Sun value) =>
///       {"x": value.at.dx, "y": value.at.dy, "strength": value.strength};
///
///   @override
///   Widget control(BuildContext context, KnobEdit<Sun> edit) => KnobControl(
///     edit.part(
///       (sun) => sun.strength,
///       (sun, to) => Sun(sun.at, to),
///       label: "Strength",
///       kind: const NumberKind(min: 0, max: 1),
///     ),
///   );
///
///   @override
///   Widget handle(BuildContext context, KnobEdit<Sun> edit) => KnobGrip(
///     edit,
///     at: (sun) => sun.at,
///     move: (sun, to) => Sun(to, sun.strength),
///   );
/// }
/// ```
@immutable
abstract class KnobKind<T extends Object> {
  /// Creates a kind.
  const KnobKind();

  /// The value of [saved], which [save] made, a person typed for the
  /// command line, or an earlier version of the talk left behind.
  ///
  /// Throws a [FormatException] saying in words for the presenter why it is
  /// no value of this kind. The slide then shows what the code says, and
  /// Studio shows the reason.
  T load(Object saved);

  /// [value] as JSON: a number, a text, a switch, or a list or map of them.
  Object save(T value);

  /// [value] in a few words.
  String show(T value) => "${save(value)}";

  /// What [load] left out of [value] and why, for a value of several of which
  /// one can be wrong and the rest right, or null.
  String? problemIn(T value) => null;

  /// What changes the value in Studio, under or beside its name.
  Widget control(BuildContext context, KnobEdit<T> edit);

  /// What is drawn over the slide in Studio to change the value there, such
  /// as a [KnobGrip], or null for nothing. It fills the slide, or the
  /// [KnobSpace] that names the knob, and is measured in its units. It can
  /// watch the signals of the slide, as a widget on the slide does.
  Widget? handle(BuildContext context, KnobEdit<T> edit) => null;
}

/// A [KnobKind] whose value is made of parts that stand on their own, each by
/// a key that stays, such as the moves of a camera.
///
/// Two people who change another part of it at once then both keep theirs, and
/// are asked only about what both changed.
///
/// ```dart
/// class LampsKind extends KnobKind<Lamps> with PartsKind<Lamps> {
///   @override
///   Map<String, Object?> save(Lamps value) => value.strengths;
/// ```
mixin PartsKind<T extends Object> on KnobKind<T> {
  /// [value] as JSON, each part by its key.
  @override
  Map<String, Object?> save(T value);

  /// What two people who change it at the same time make of it together, for a
  /// change that begins while the slide shows what [read] gives, or null while
  /// there is no slide.
  ///
  /// Give a [PartsRule] of your own where two parts can be in the way of each
  /// other. It is asked for before the change, and goes with it to what writes
  /// the file, so have it hold what it needs of the slide as plain numbers and
  /// text.
  PartsRule ruleIn(SignalReader? read) => const PartsRule();

  /// What [value] says of each of its parts, for the cards on which its versions
  /// are compared, or null where [show] says enough in one line.
  ///
  /// Two values that are not the same should never read the same.
  SaidParts? partsOf(T value) => null;
}

/// What a value with several parts says of each ([PartsKind.partsOf]), in the
/// order to read them in.
typedef SaidParts = ({
  List<({String name, String words})> parts,

  /// What someone has to know to read the parts, or null.
  String? note,
});

/// A number from [min] to [max], with a slider where it has both.
class NumberKind extends KnobKind<double> {
  /// Creates a kind of number.
  const NumberKind({this.min, this.max, this.step, this.unit});

  /// The least it can be, or null.
  final double? min;

  /// The most it can be, or null.
  final double? max;

  /// How far one step of a drag or an arrow key goes, or null for a step
  /// that suits the limits.
  final double? step;

  /// What stands behind the number, such as `°`.
  final String? unit;

  @override
  double load(Object saved) {
    final number = _numberOf(_bare(saved), "Enter a number");
    if (number >= (min ?? number) && number <= (max ?? number)) return number;
    throw FormatException(_limits(min, max, _numberText));
  }

  /// [saved] without the unit a person may have typed behind it.
  Object _bare(Object saved) => switch ((saved, unit?.trim())) {
    (final String text, final unit?) when text.trimRight().endsWith(unit) =>
      text.trimRight().substring(0, text.trimRight().length - unit.length),
    _ => saved,
  };

  @override
  Object save(double value) => value;

  /// The number, no finer than a tenth of a step.
  @override
  String show(double value) {
    final step = this.step ?? _stepOfLimits;
    final near = step == null ? value : value.inKnobSteps(step / 10);
    return "${_numberText(near)}${unit ?? ""}";
  }

  double? get _stepOfLimits => switch ((min, max)) {
    (final min?, final max?) when max > min => (max - min).knobStep,
    _ => null,
  };

  @override
  Widget control(BuildContext context, KnobEdit<double> edit) =>
      KnobNumber(edit, min: min, max: max, step: step, unit: unit);
}

/// A whole number from [min] to [max].
class IntegerKind extends KnobKind<int> {
  /// Creates a kind of whole number.
  const IntegerKind({this.min, this.max});

  /// The least it can be, or null.
  final int? min;

  /// The most it can be, or null.
  final int? max;

  @override
  int load(Object saved) {
    final number = _numberOf(saved, "Enter a whole number");
    if (number != number.roundToDouble()) {
      throw const FormatException("Enter a whole number");
    }
    final whole = number.toInt();
    if (whole >= (min ?? whole) && whole <= (max ?? whole)) return whole;
    throw FormatException(_limits(min, max, (n) => "$n"));
  }

  @override
  Object save(int value) => value;

  @override
  Widget control(BuildContext context, KnobEdit<int> edit) => KnobNumber(
    edit.part((n) => n.toDouble(), (_, n) => n.round()),
    min: min?.toDouble(),
    max: max?.toDouble(),
    step: 1,
    show: _numberText,
    read: (text) => load(text).toDouble(),
  );
}

/// A length of time, no longer than [max], written as `1.5s` or `250ms` or
/// as a number of milliseconds.
class DurationKind extends KnobKind<Duration> {
  /// Creates a kind of duration.
  const DurationKind({this.max});

  /// The longest it can be, or null.
  final Duration? max;

  static final _written = RegExp(r"^\s*([0-9.]+)\s*(ms|s)\s*$");

  @override
  Duration load(Object saved) {
    final match = saved is String ? _written.firstMatch(saved) : null;
    final amount = _numberOf(match?[1] ?? saved, "Try 1.5s or 250ms");
    final time = match?[2] == "s" ? amount.seconds : amount.ms;
    if (!time.isNegative && time <= (max ?? time)) return time;
    throw FormatException(
      max == null ? "Enter 0 or more" : "Enter 0 to ${show(max!)}",
    );
  }

  @override
  Object save(Duration value) =>
      "${_numberText(value.inMicroseconds / 1000)}ms";

  @override
  String show(Duration value) => value < 1.seconds && value > Duration.zero
      ? "${_numberText(value.inMicroseconds / 1000)} ms"
      : "${_numberText(value.inMicroseconds / 1000000)} s";

  /// The control, in which a number without a unit is one of the unit the
  /// time shows.
  @override
  Widget control(BuildContext context, KnobEdit<Duration> edit) {
    final unit = show(edit.value).split(" ").last;
    return KnobNumber(
      edit.part((time) => time.inMicroseconds / 1000, (_, ms) => ms.ms),
      min: 0,
      max: max == null ? null : max!.inMicroseconds / 1000,
      step: 50,
      show: (ms) => show(ms.ms),
      read: (text) {
        final bare = double.tryParse(text.trim()) != null;
        return load(bare ? "$text$unit" : text).inMicroseconds / 1000;
      },
    );
  }
}

String _limits<N extends num>(N? min, N? max, String Function(N) show) =>
    switch ((min, max)) {
      (final min?, final max?) => "Enter ${show(min)} to ${show(max)}",
      (final min?, null) => "Enter ${show(min)} or more",
      (null, final max?) => "Enter ${show(max)} or less",
      _ => "Enter a number",
    };

/// Something that is on or off.
class ToggleKind extends KnobKind<bool> {
  /// Creates a kind of switch.
  const ToggleKind();

  @override
  bool load(Object saved) =>
      saved is bool ? saved : throw const FormatException("Choose on or off");

  @override
  Object save(bool value) => value;

  @override
  String show(bool value) => value ? "On" : "Off";

  @override
  Widget control(BuildContext context, KnobEdit<bool> edit) => KnobSwitch(edit);
}

/// One of a few [choices], by its id. The words of a choice and its place in
/// the list can change without losing what was chosen.
class ChoiceKind extends KnobKind<String> {
  /// Creates a choice between the ids of [choices], each with its words.
  const ChoiceKind(this.choices);

  /// The words of each choice, by its id.
  final Map<String, String> choices;

  @override
  String load(Object saved) => saved is String && choices.containsKey(saved)
      ? saved
      : throw FormatException('"$saved" isn\'t an option');

  @override
  Object save(String value) => value;

  @override
  String show(String value) => choices[value] ?? value;

  @override
  Widget control(BuildContext context, KnobEdit<String> edit) =>
      KnobChoice(edit, choices);
}

/// A text, which may have several [lines].
class TextKind extends KnobKind<String> {
  /// Creates a kind of text with room for [lines].
  const TextKind({this.lines = 1});

  /// How many lines there is room for in Studio.
  final int lines;

  @override
  String load(Object saved) =>
      saved is String ? saved : throw const FormatException("Enter text");

  @override
  Object save(String value) => value;

  @override
  String show(String value) => value.isEmpty ? "Empty" : value;

  @override
  Widget control(BuildContext context, KnobEdit<String> edit) =>
      KnobEntry<String>(
        edit,
        show: (text) => text,
        read: (text) => text,
        lines: lines,
      );
}

/// A colour, for which Studio suggests [swatches].
class ColorKind extends KnobKind<Color> {
  /// Creates a kind of colour.
  const ColorKind({this.swatches = const []});

  /// Colours that suit the talk, to pick with one press.
  final List<Color> swatches;

  static final _hex = RegExp(r"^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$");

  @override
  Color load(Object saved) {
    final match = saved is String ? _hex.firstMatch(saved.trim()) : null;
    final digits = match?[1];
    if (digits == null) {
      throw const FormatException("Enter a color like #3A5BFF");
    }
    return Color(int.parse(digits.padLeft(8, "f"), radix: 16));
  }

  @override
  Object save(Color value) {
    final digits = value.toARGB32().toRadixString(16).padLeft(8, "0");
    return "#${digits.startsWith("ff") ? digits.substring(2) : digits}"
        .toUpperCase();
  }

  @override
  Widget control(BuildContext context, KnobEdit<Color> edit) =>
      KnobColor(edit, swatches: swatches);
}

/// A place on the slide, in its units, dragged with a dot.
class PositionKind extends KnobKind<Offset> {
  /// Creates a kind of place.
  const PositionKind({this.anchor = Alignment.topLeft, this.step = 1});

  /// Which point of what is moved lies at the place ([KnobGrip.anchor]).
  final Alignment anchor;

  /// How far one step goes, such as 0.01 in a [KnobSpace] from 0 to 1.
  final double step;

  @override
  Offset load(Object saved) => switch (saved) {
    {"x": final num x, "y": final num y} => Offset(x.toDouble(), y.toDouble()),
    _ => throw const FormatException("Enter X and Y coordinates"),
  };

  @override
  Object save(Offset value) => {"x": value.dx, "y": value.dy};

  @override
  String show(Offset value) =>
      "${_numberText(value.dx)}, ${_numberText(value.dy)}";

  @override
  Widget control(BuildContext context, KnobEdit<Offset> edit) => _pair(
    KnobNumber(
      edit.part((at) => at.dx, (at, x) => Offset(x, at.dy), label: "X"),
      lead: "X",
      step: step,
    ),
    KnobNumber(
      edit.part((at) => at.dy, (at, y) => Offset(at.dx, y), label: "Y"),
      lead: "Y",
      step: step,
    ),
  );

  @override
  Widget handle(BuildContext context, KnobEdit<Offset> edit) => KnobGrip(
    edit,
    at: (at) => at,
    move: (_, to) => to._inSteps(step),
    anchor: anchor,
    step: step,
  );
}

/// Two controls beside each other.
Widget _pair(Widget one, Widget other) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  spacing: 6,
  children: [
    Expanded(child: one),
    Expanded(child: other),
  ],
);

extension on Offset {
  Offset _inSteps(double step) =>
      Offset(dx.inKnobSteps(step), dy.inKnobSteps(step));
}

/// A place and a size on the slide, in its units, dragged by its middle and
/// resized by its corners.
class BoxKind extends KnobKind<Rect> {
  /// Creates a kind of box.
  const BoxKind({this.step = 1});

  /// How far one step goes, such as 0.01 in a [KnobSpace] from 0 to 1. A side
  /// is never shorter than one.
  final double step;

  @override
  Rect load(Object saved) => switch (saved) {
    {
      "x": final num x,
      "y": final num y,
      "width": final num width,
      "height": final num height,
    }
        when width > 0 && height > 0 =>
      Rect.fromLTWH(
        x.toDouble(),
        y.toDouble(),
        width.toDouble(),
        height.toDouble(),
      ),
    _ => throw const FormatException(
      "Enter X and Y. Width and height must be greater than zero.",
    ),
  };

  @override
  Object save(Rect value) => {
    "x": value.left,
    "y": value.top,
    "width": value.width,
    "height": value.height,
  };

  @override
  String show(Rect value) =>
      "${_numberText(value.left)}, ${_numberText(value.top)}, "
      "${_numberText(value.width)} × ${_numberText(value.height)}";

  @override
  Widget control(BuildContext context, KnobEdit<Rect> edit) {
    KnobNumber side(
      String lead,
      String label,
      double Function(Rect box) read,
      Rect Function(Rect box, double to) write, {
      double? min,
    }) => KnobNumber(
      edit.part(read, write, label: label),
      lead: lead,
      min: min,
      step: step,
    );
    return Column(
      spacing: 6,
      children: [
        _pair(
          side(
            "X",
            "X",
            (box) => box.left,
            (box, x) => box.shift(Offset(x - box.left, 0)),
          ),
          side(
            "Y",
            "Y",
            (box) => box.top,
            (box, y) => box.shift(Offset(0, y - box.top)),
          ),
        ),
        _pair(
          side(
            "W",
            "Width",
            (box) => box.width,
            (box, width) => box.topLeft & Size(width, box.height),
            min: step,
          ),
          side(
            "H",
            "Height",
            (box) => box.height,
            (box, height) => box.topLeft & Size(box.width, height),
            min: step,
          ),
        ),
      ],
    );
  }

  @override
  Widget handle(BuildContext context, KnobEdit<Rect> edit) => KnobGrips(
    children: [
      KnobGrip(
        edit,
        at: (box) => box.topLeft,
        area: (box) => box,
        move: (box, to) => to._inSteps(step) & box.size,
        step: step,
      ),
      for (final corner in const [
        Alignment.topLeft,
        Alignment.topRight,
        Alignment.bottomLeft,
        Alignment.bottomRight,
      ])
        KnobGrip(
          edit,
          at: corner.withinRect,
          cursor: corner.x == corner.y
              ? SystemMouseCursors.resizeUpLeftDownRight
              : SystemMouseCursors.resizeUpRightDownLeft,
          anchor: corner,
          shape: BoxShape.rectangle,
          move: (box, to) => _resized(box, corner, to._inSteps(step)),
          step: step,
        ),
    ],
  );

  Rect _resized(Rect box, Alignment corner, Offset to) => Rect.fromLTRB(
    corner.x < 0 ? min(to.dx, box.right - step) : box.left,
    corner.y < 0 ? min(to.dy, box.bottom - step) : box.top,
    corner.x > 0 ? max(to.dx, box.left + step) : box.right,
    corner.y > 0 ? max(to.dy, box.top + step) : box.bottom,
  );
}

/// Rows made of [fields], each a knob of any kind, such as a name and
/// points. Studio can add, change, move and remove rows.
class RowsKind extends KnobKind<List<KnobValues>> {
  /// Creates a kind of rows. Every field needs a [Knob.name] of its own.
  RowsKind(List<Knob<Object>> fields) : fields = List.unmodifiable(fields) {
    final names = {for (final field in fields) field.name};
    if (names.length == fields.length && names.isNotEmpty) return;
    throw ArgumentError.value(
      fields.map((field) => field.name),
      "fields",
      "Every field needs a name of its own",
    );
  }

  /// The fields of every row, in the order they are shown.
  final List<Knob<Object>> fields;

  /// The rows of [saved]. A field that is wrong has its fallback, and the
  /// row keeps what was saved of it ([problemIn]).
  @override
  List<KnobValues> load(Object saved) {
    if (saved is! List) throw const FormatException("Expected a list of rows");
    return List.unmodifiable([
      for (final (index, row) in saved.indexed)
        if (row is Map)
          KnobValues.saved(fields, (field) => row[field.name])
        else
          throw FormatException("Can't read the fields in row ${index + 1}"),
    ]);
  }

  @override
  Object save(List<KnobValues> value) => [
    for (final row in value)
      {for (final field in fields) field.name: row.savedOf(field)},
  ];

  @override
  String? problemIn(List<KnobValues> value) {
    final problems = [
      for (final (index, row) in value.indexed)
        for (final field in fields)
          if (row.problemOf(field) case final problem?)
            "Row ${index + 1}, ${field.label}: $problem",
    ];
    return problems.isEmpty ? null : problems.join("\n");
  }

  @override
  String show(List<KnobValues> value) => value.isEmpty
      ? "No rows"
      : [
          for (final row in value)
            fields.map((field) => field.kind.show(row.read(field))).join(" "),
        ].join(", ");

  @override
  Widget control(BuildContext context, KnobEdit<List<KnobValues>> edit) =>
      KnobRows(edit, fields);
}

double _numberOf(Object? saved, String problem) {
  final number = switch (saved) {
    final num number => number.toDouble(),
    final String text => double.tryParse(text.trim()),
    _ => null,
  };
  if (number != null && number.isFinite) return number;
  throw FormatException(problem);
}

String _numberText(double value) {
  final text = value.toStringAsFixed(3);
  return text.contains(".") ? text.replaceFirst(RegExp(r"\.?0+$"), "") : text;
}
