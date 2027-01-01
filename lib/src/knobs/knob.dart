import "dart:convert";

import "package:collection/collection.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/core/signal.dart";

/// A named value of a talk that can be changed from outside its code, such
/// as how far a ship turns, where a label stands or who got points.
///
/// A knob is a [Signal]: read it with `ref.read` in an animation script or
/// `ref.watch` in a widget, like any other signal. It has its [fallback]
/// until the [Overrides] of the [Signals] it is read from give a value for
/// its [name]: from the talk's studio file, or from a tool that draws a
/// slide with several values side by side. Its value is fixed from where the
/// slide starts; an animation may still set or animate it like any signal,
/// and going back a stage starts it from that value again.
///
/// Its [kind] says what the value is, how it is saved, and what Studio
/// offers to change it with. The ready kinds have a constructor here; a talk
/// can bring a [KnobKind] of its own.
///
/// Studio offers the knobs that [Slide.controls] and [Deck.controls] list,
/// and those of a [StudioPanel]. The same knob can be a field of a recorded
/// result ([PresenterInterface.outcomeFields]) and of a row ([Knob.rows]).
///
/// ```dart
/// final shipTurn = Knob.number("shipTurn", 0.6, min: 0, max: 1);
/// final pour = Knob.duration("pour", 800.ms);
/// final label = Knob.position("label", const Offset(400, 300));
///
/// yield wait(ref.read(pour));
/// ```
class Knob<T extends Object> extends Signal<T> implements StudioControl {
  /// A knob called [name] with [fallback] as its value until it is set, of
  /// any [kind], also one of the talk's own. Studio calls it [label], or
  /// else its name in words.
  ///
  /// Throws an [ArgumentError] when [fallback] is no value of [kind].
  Knob(this.name, this.fallback, {required this.kind, String? label})
    : label = label ?? _inWords(name),
      super.internal(
        () => GivenSignalData<T>(fallback, debugLabel: name),
        debugLabel: name,
      ) {
    StudioSetting.knob.check(name);
    if (this.label.trim().isEmpty) throw ArgumentError.value(label, "label");
    if (problemOf(kind.save(fallback)) case final problem?) {
      throw ArgumentError.value(fallback, "fallback", problem);
    }
  }

  /// A knob of a number from [min] to [max], in steps of [step] when it is
  /// dragged. Studio shows [unit] behind it, such as `°`.
  static Knob<double> number(
    String name,
    double fallback, {
    double? min,
    double? max,
    double? step,
    String? unit,
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: NumberKind(min: min, max: max, step: step, unit: unit),
  );

  /// A knob of a whole number from [min] to [max].
  static Knob<int> integer(
    String name,
    int fallback, {
    int? min,
    int? max,
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: IntegerKind(min: min, max: max),
  );

  /// A knob of a duration, no longer than [max].
  static Knob<Duration> duration(
    String name,
    Duration fallback, {
    Duration? max,
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: DurationKind(max: max),
  );

  /// A knob that is on or off.
  static Knob<bool> toggle(
    String name, {
    required bool fallback,
    String? label,
  }) => Knob(name, fallback, label: label, kind: const ToggleKind());

  /// A knob of one of [choices], by its id. The words of a choice and its
  /// place in the list can change without losing what was chosen.
  static Knob<String> choice(
    String name,
    String fallback,
    Map<String, String> choices, {
    String? label,
  }) => Knob(name, fallback, label: label, kind: ChoiceKind(choices));

  /// A knob of a text, which may have several [lines].
  static Knob<String> text(
    String name,
    String fallback, {
    int lines = 1,
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: TextKind(lines: lines),
  );

  /// A knob of a colour, for which Studio suggests [swatches].
  static Knob<Color> color(
    String name,
    Color fallback, {
    List<Color> swatches = const [],
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: ColorKind(swatches: swatches),
  );

  /// A knob of a place on the slide, from the top left of the slide or of
  /// the [KnobSpace] that names it. Studio offers it to drag, with a dot
  /// beside what lies there: say with [anchor] which point of it does. It
  /// goes in steps of [step], which is small in a space from 0 to 1.
  static Knob<Offset> position(
    String name,
    Offset fallback, {
    Alignment anchor = Alignment.topLeft,
    double step = 1,
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: PositionKind(anchor: anchor, step: step),
  );

  /// A knob of a place and a size on the slide, from the top left of the
  /// slide or of the [KnobSpace] that names it. Studio offers it to drag and
  /// to resize, in steps of [step].
  static Knob<Rect> box(
    String name,
    Rect fallback, {
    double step = 1,
    String? label,
  }) => Knob(
    name,
    fallback,
    label: label,
    kind: BoxKind(step: step),
  );

  /// A knob of rows made of [fields], such as a name and points. Studio can
  /// add, change, move and remove rows. Read a field of a row with
  /// [KnobValues.read].
  ///
  /// ```dart
  /// final player = Knob.text("player", "");
  /// final points = Knob.integer("points", 0, min: 0);
  /// final scores = Knob.rows("scores", [player, points], [
  ///   KnobValues({player: "Blue team", points: 3}),
  /// ]);
  /// ```
  static Knob<List<KnobValues>> rows(
    String name,
    List<Knob<Object>> fields,
    List<KnobValues> fallback, {
    String? label,
  }) => Knob(
    name,
    List.unmodifiable([
      for (final row in fallback) KnobValues.saved(fields, row.savedOf),
    ]),
    label: label,
    kind: RowsKind(fields),
  );

  /// What the knob is called where it is saved, unique in the talk.
  final String name;

  @override
  final String label;

  /// The value of the knob until it is set.
  final T fallback;

  /// What the value is, how it is saved and how Studio changes it.
  final KnobKind<T> kind;

  /// Starts with the value the [Overrides] of [signals] give for [name], if
  /// the knob takes it.
  @override
  SignalData<T> startIn(Signals signals) =>
      GivenSignalData<T>(valueIn(signals.overrides), debugLabel: name);

  /// The value the knob has with [overrides]: what they give for [name], or
  /// [fallback] where they give none or one the knob does not take, such as
  /// a choice that is gone ([problemIn]).
  T valueIn(Overrides overrides) {
    final saved = _savedIn(overrides);
    if (saved == null) return fallback;
    return _load(saved).value ?? fallback;
  }

  /// Why the knob does not take the value [overrides] give for [name], or
  /// null when it does or there is none.
  String? problemIn(Overrides overrides) {
    final saved = _savedIn(overrides);
    return saved == null ? null : problemOf(saved);
  }

  /// Why the knob does not take [saved], a value as it is saved, or null
  /// when it does.
  String? problemOf(Object? saved) => _load(saved).problem;

  /// [saved], a value as it is saved, in words, or as the file has it when the
  /// knob does not take it.
  String describe(Object? saved) => switch (_load(saved).value) {
    null => jsonEncode(saved),
    final value => kind.show(value),
  };

  @override
  List<Knob<Object>> get knobs => [this];

  @override
  List<StudioControl> get handled => [this];

  @override
  Widget build(BuildContext context, KnobEdit<KnobValues> edit) =>
      KnobControl(edit.of(this));

  @override
  Widget? buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      kind.handle(context, _in(edit));

  KnobEdit<T> _in(KnobEdit<KnobValues> edit) => KnobEdit(
    label: label,
    spoken: label == edit.label ? edit.spoken : "${edit.spoken}, $label",
    kind: kind,
    unread: edit.unread,
    back: edit.back,
    value: () => edit.value.read(this),
    original: () => edit.original.read(this),
    problem: () => edit.value.warningOf(this),
    onStart: edit.start,
    onChange: (value) => edit.changePart(edit.value.having(this, value)),
    onDone: edit.done,
    onCancel: edit.cancel,
  );

  Object? _savedIn(Overrides overrides) =>
      overrides.valueOf(StudioSetting.knob, name);

  /// What [saved] gives, or else the fallback.
  _Entry _entryOf(Object? saved) {
    if (saved == null) {
      return (value: fallback, saved: kind.save(fallback), problem: null);
    }
    final (:value, :problem) = _load(saved);
    return (
      value: value ?? fallback,
      saved: value == null ? saved : kind.save(value),
      problem: problem,
    );
  }

  T _fitting(Object value) => switch (value) {
    final T value => value,
    final int whole when 0.0 is T => whole.toDouble() as T,
    _ => throw ArgumentError.value(value, name, "is no $T"),
  };

  /// Loads [saved], or as much of it as fits, and never throws: a kind of the
  /// talk may trip over a value it did not save itself, and the show has to go
  /// on.
  ({T? value, String? problem}) _load(Object? saved) {
    if (saved == null) return (value: null, problem: "Missing value");
    try {
      final value = kind.load(saved);
      return (value: value, problem: kind.problemIn(value));
    } on FormatException catch (error) {
      return (value: null, problem: error.message);
    } on Object {
      return (value: null, problem: '"$saved" isn\'t valid for $label');
    }
  }

  static String _inWords(String name) {
    final words = name
        .replaceAllMapped(
          RegExp("([a-z0-9])([A-Z])"),
          (match) => "${match[1]} ${match[2]!.toLowerCase()}",
        )
        .replaceAll(RegExp(r"[_.\-]+"), " ")
        .trim();
    return words.isEmpty ? name : words[0].toUpperCase() + words.substring(1);
  }
}

/// The edits of the knobs in an edit of several.
extension EditKnobs on KnobEdit<KnobValues> {
  /// The edit of [knob] alone, one of those of the panel or the row.
  KnobEdit<T> of<T extends Object>(Knob<T> knob) => knob._in(this);
}

/// A value for each of a few knobs: those a [StudioPanel] changes together,
/// or the fields of one row of a [Knob.rows].
@immutable
class KnobValues {
  /// Creates [values], by their knob. A knob left out has its
  /// [Knob.fallback].
  ///
  /// Throws an [ArgumentError] for a value of another type than its knob.
  KnobValues([Map<Knob<Object>, Object> values = const {}])
    : _entries = {
        for (final MapEntry(key: knob, :value) in values.entries)
          knob.name: (
            value: knob._fitting(value),
            saved: knob.kind.save(knob._fitting(value)),
            problem: null,
          ),
      },
      _isWhole = false;

  /// The values of [knobs] that [saved] gives, as they are saved. A knob
  /// that is given none, or does not take its value, has its fallback, and
  /// says why it does not take one ([problemOf]).
  KnobValues.saved(
    List<Knob<Object>> knobs,
    Object? Function(Knob<Object> knob) saved,
  ) : _entries = {
        for (final knob in knobs) knob.name: knob._entryOf(saved(knob)),
      },
      _isWhole = true;

  const KnobValues._(this._entries, {required bool isWhole})
    : _isWhole = isWhole;

  final Map<String, _Entry> _entries;

  /// Whether these are all the knobs there are, so another one is a mistake.
  final bool _isWhole;

  _Entry? _entryOf(Knob<Object> knob) {
    final entry = _entries[knob.name];
    if (entry != null || !_isWhole) return entry;
    throw StateError(
      'The knob "${knob.name}" is not one of the knobs here. Add it to the '
      "knobs of the panel, or to the fields of the rows",
    );
  }

  /// The value of [knob].
  ///
  /// Throws a [StateError] when a panel or a row does not have it.
  T read<T extends Object>(Knob<T> knob) =>
      _entryOf(knob)?.value as T? ?? knob.fallback;

  /// Why [knob] did not take the value that is saved for it, or not all of
  /// it, or null.
  String? problemOf(Knob<Object> knob) => _entryOf(knob)?.problem;

  /// [problemOf], for whoever changes [knob]: also that the slide shows its
  /// default, where it took nothing of what is saved, and how to be rid of it
  /// with the arrow beside its name ([KnobControl]).
  String? warningOf(Knob<Object> knob) {
    final entry = _entryOf(knob);
    final problem = entry?.problem;
    if (entry == null || problem == null) return null;
    return knob._load(entry.saved).value == null
        ? "$problem\nThe slide uses the default. Use the reset arrow to remove "
              "the saved edits."
        : problem;
  }

  /// The value of [knob] as it is saved, also one the knob does not take.
  Object savedOf(Knob<Object> knob) =>
      _entryOf(knob)?.saved ?? knob.kind.save(knob.fallback);

  /// These values with [value] for [knob].
  ///
  /// Throws an [ArgumentError] when it is of another type than the knob, and
  /// a [StateError] when a panel or a row does not have the knob. A whole
  /// number fits a knob of any number.
  KnobValues having<T extends Object>(Knob<T> knob, T value) {
    _entryOf(knob);
    return KnobValues._({
      ..._entries,
      ...KnobValues({knob: value})._entries,
    }, isWhole: _isWhole);
  }

  Map<String, Object> get _saved => {
    for (final MapEntry(key: name, value: entry) in _entries.entries)
      name: entry.saved,
  };

  @override
  bool operator ==(Object other) =>
      other is KnobValues &&
      const DeepCollectionEquality().equals(other._saved, _saved);

  @override
  int get hashCode => const DeepCollectionEquality().hash(_saved);

  @override
  String toString() => "$_saved";
}

/// The value of a knob, how it is saved, and why that is not all the value.
typedef _Entry = ({Object value, Object saved, String? problem});

/// The value of one knob that a slide read: what it is set to and what it
/// would be otherwise.
class KnobSetting {
  /// Creates the setting of [knob] at [value].
  const KnobSetting(this.knob, this.value, {this.problem});

  /// The knob that was read.
  final Knob<Object> knob;

  /// The value the knob is set to.
  final Object value;

  /// Why the knob did not take the value it was given, or null.
  final String? problem;

  /// The name of the knob.
  String get name => knob.name;

  /// The value the knob has when it is not set.
  Object get fallback => knob.fallback;

  /// The setting as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "name": name,
    "value": knob.kind.save(value),
    "fallback": knob.kind.save(fallback),
    "problem": ?problem,
  };

  @override
  String toString() => [
    "$name = ${knob.kind.save(value)}",
    if (value != fallback) " (fallback ${knob.kind.save(fallback)})",
    if (problem case final problem?) ". $problem",
  ].join();
}
