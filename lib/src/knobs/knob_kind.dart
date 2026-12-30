import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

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
///   Widget control(KnobEdit<Sun> edit) => KnobPart(
///     edit.part((sun) => sun.strength, (sun, to) => Sun(sun.at, to)),
///     label: "Strength",
///     kind: const NumberKind(min: 0, max: 1),
///   );
///
///   @override
///   Widget handle(KnobEdit<Sun> edit) => KnobGrip(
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

  /// What changes the value in Studio, under or beside its name.
  Widget control(KnobEdit<T> edit);

  /// What is drawn over the slide in Studio to change the value there, such
  /// as a [KnobGrip], or null for nothing. It fills the slide, or the
  /// [KnobSpace] that names the knob, and is measured in its units. It can
  /// watch the signals of the slide, as a widget on the slide does.
  Widget? handle(KnobEdit<T> edit) => null;
}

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
    final number = _numberOf(saved, "Write a number");
    if (number >= (min ?? number) && number <= (max ?? number)) return number;
    throw FormatException(_limits("a number", min, max, _numberText));
  }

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
  Widget control(KnobEdit<double> edit) => KnobNumber(
    edit,
    min: min,
    max: max,
    step: step,
    show: show,
    read: (text) => load(switch (unit) {
      final unit? when text.trim().endsWith(unit) => text.trim().substring(
        0,
        text.trim().length - unit.length,
      ),
      _ => text,
    }),
  );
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
    final number = _numberOf(saved, "Write a whole number");
    if (number != number.roundToDouble()) {
      throw const FormatException("Write a whole number");
    }
    final whole = number.toInt();
    if (whole >= (min ?? whole) && whole <= (max ?? whole)) return whole;
    throw FormatException(_limits("a whole number", min, max, (n) => "$n"));
  }

  @override
  Object save(int value) => value;

  @override
  Widget control(KnobEdit<int> edit) => KnobNumber(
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
    final amount = _numberOf(
      match?[1] ?? saved,
      "Write a time such as 1.5s or 250ms",
    );
    final time = match?[2] == "s" ? amount.seconds : amount.ms;
    if (!time.isNegative && time <= (max ?? time)) return time;
    throw FormatException(
      max == null
          ? "A time cannot be below zero"
          : "Write a time of at most ${show(max!)}",
    );
  }

  @override
  Object save(Duration value) =>
      "${_numberText(value.inMicroseconds / 1000)}ms";

  @override
  String show(Duration value) => value < 1.seconds && value > Duration.zero
      ? "${_numberText(value.inMicroseconds / 1000)} ms"
      : "${_numberText(value.inMicroseconds / 1000000)} s";

  @override
  Widget control(KnobEdit<Duration> edit) => KnobNumber(
    edit.part((time) => time.inMicroseconds / 1000, (_, ms) => ms.ms),
    min: 0,
    max: max == null ? null : max!.inMicroseconds / 1000,
    step: 50,
    show: (ms) => show(ms.ms),
    read: (text) =>
        load(
          double.tryParse(text.trim()) == null ? text : "${text.trim()}s",
        ).inMicroseconds /
        1000,
  );
}

String _limits<N extends num>(
  String what,
  N? min,
  N? max,
  String Function(N) show,
) => switch ((min, max)) {
  (final min?, final max?) => "Write $what from ${show(min)} to ${show(max)}",
  (final min?, null) => "Write $what of at least ${show(min)}",
  (null, final max?) => "Write $what of at most ${show(max)}",
  _ => "Write $what",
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
  Widget control(KnobEdit<bool> edit) => KnobSwitch(edit);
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
      : throw FormatException('"$saved" is not one of the choices');

  @override
  Object save(String value) => value;

  @override
  String show(String value) => choices[value] ?? value;

  @override
  Widget control(KnobEdit<String> edit) => KnobChoice(edit, choices);
}

/// A text, which may have several [lines].
class TextKind extends KnobKind<String> {
  /// Creates a kind of text with room for [lines].
  const TextKind({this.lines = 1});

  /// How many lines there is room for in Studio.
  final int lines;

  @override
  String load(Object saved) =>
      saved is String ? saved : throw const FormatException("Write a text");

  @override
  Object save(String value) => value;

  @override
  String show(String value) => value.isEmpty ? "Empty" : value;

  @override
  Widget control(KnobEdit<String> edit) => KnobEntry<String>(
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
      throw const FormatException("Write a colour as #3A5BFF");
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
  Widget control(KnobEdit<Color> edit) => KnobColor(edit, swatches: swatches);
}

/// A place on the slide, in its units, dragged with a dot.
class PositionKind extends KnobKind<Offset> {
  /// Creates a kind of place.
  const PositionKind({this.anchor = Alignment.topLeft});

  /// Which point of what is moved lies at the place ([KnobGrip.anchor]).
  final Alignment anchor;

  @override
  Offset load(Object saved) => switch (saved) {
    {"x": final num x, "y": final num y} => Offset(x.toDouble(), y.toDouble()),
    _ => throw const FormatException("A place has an x and a y"),
  };

  @override
  Object save(Offset value) => {"x": value.dx, "y": value.dy};

  @override
  String show(Offset value) =>
      "${_numberText(value.dx)}, ${_numberText(value.dy)}";

  @override
  Widget control(KnobEdit<Offset> edit) => KnobMeasures([
    ("X", edit.part((at) => at.dx, (at, x) => Offset(x, at.dy))),
    ("Y", edit.part((at) => at.dy, (at, y) => Offset(at.dx, y))),
  ]);

  @override
  Widget handle(KnobEdit<Offset> edit) =>
      KnobGrip(edit, at: (at) => at, move: (_, to) => to, anchor: anchor);
}

/// A place and a size on the slide, in its units, dragged by its middle and
/// resized by its corners.
class BoxKind extends KnobKind<Rect> {
  /// Creates a kind of box.
  const BoxKind();

  /// The smallest a side can be dragged.
  static const _least = 8.0;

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
      "A box has an x, a y, a width and a height",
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
  Widget control(KnobEdit<Rect> edit) => KnobMeasures(
    [
      (
        "X",
        edit.part(
          (box) => box.left,
          (box, x) => Rect.fromLTWH(x, box.top, box.width, box.height),
        ),
      ),
      (
        "Y",
        edit.part(
          (box) => box.top,
          (box, y) => Rect.fromLTWH(box.left, y, box.width, box.height),
        ),
      ),
      (
        "W",
        edit.part(
          (box) => box.width,
          (box, w) => Rect.fromLTWH(box.left, box.top, w, box.height),
        ),
      ),
      (
        "H",
        edit.part(
          (box) => box.height,
          (box, h) => Rect.fromLTWH(box.left, box.top, box.width, h),
        ),
      ),
    ],
    least: const {"W": 1, "H": 1},
  );

  @override
  Widget handle(KnobEdit<Rect> edit) => KnobGrips(
    children: [
      KnobGrip(
        edit,
        at: (box) => box.topLeft,
        area: (box) => box,
        move: (box, to) => to & box.size,
      ),
      for (final (x, y) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)])
        KnobGrip(
          edit,
          at: Alignment(x.toDouble(), y.toDouble()).withinRect,
          cursor: x == y
              ? SystemMouseCursors.resizeUpLeftDownRight
              : SystemMouseCursors.resizeUpRightDownLeft,
          anchor: Alignment(x.toDouble(), y.toDouble()),
          shape: BoxShape.rectangle,
          move: (box, to) => Rect.fromLTRB(
            x < 0 ? min(to.dx, box.right - _least) : box.left,
            y < 0 ? min(to.dy, box.bottom - _least) : box.top,
            x > 0 ? max(to.dx, box.left + _least) : box.right,
            y > 0 ? max(to.dy, box.top + _least) : box.bottom,
          ),
        ),
    ],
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

  @override
  List<KnobValues> load(Object saved) {
    if (saved is! List) throw const FormatException("There are no rows");
    return List.unmodifiable([
      for (final (index, row) in saved.indexed)
        if (row is Map)
          KnobValues({
            for (final field in fields)
              if (row[field.name] case final Object part)
                field: _loadField(field, part, index),
          })
        else
          throw FormatException("Row ${index + 1} has no fields"),
    ]);
  }

  static Object _loadField(Knob<Object> field, Object part, int index) {
    try {
      return field.kind.load(part);
    } on FormatException catch (error) {
      throw FormatException(
        "${field.label} in row ${index + 1}: ${error.message}",
      );
    }
  }

  @override
  Object save(List<KnobValues> value) => [
    for (final row in value)
      {
        for (final field in fields)
          field.name: field.kind.save(row.read(field)),
      },
  ];

  @override
  String show(List<KnobValues> value) => value.isEmpty
      ? "No rows"
      : [
          for (final row in value)
            fields.map((field) => field.kind.show(row.read(field))).join(" "),
        ].join(", ");

  @override
  Widget control(KnobEdit<List<KnobValues>> edit) => KnobRows(edit, fields);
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
