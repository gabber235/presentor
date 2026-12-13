import "package:meta/meta.dart";

/// What a row of the studio sets: the hold of a stage, the length of a beat
/// or the time of a mark, each in its own table.
enum StudioKind {
  /// How long a stage stays up, from its press to the next.
  hold("holds"),

  /// How long a beat lasts.
  beat("beats"),

  /// When a mark lies within its beat, from the beat's start.
  mark("marks");

  const StudioKind(this.table);

  /// The table of the studio file that holds the rows of this kind.
  final String table;
}

/// Every timing of a talk's studio file at one moment: the [holds], [beats]
/// and [marks] by key, as the framework's `Overrides` take them.
@immutable
class StudioTimes {
  /// Creates the timings of [holds], [beats] and [marks], keeping
  /// unmodifiable copies of the maps.
  StudioTimes({
    Map<String, Duration> holds = const {},
    Map<String, Duration> beats = const {},
    Map<String, Duration> marks = const {},
  }) : holds = Map.unmodifiable(holds),
       beats = Map.unmodifiable(beats),
       marks = Map.unmodifiable(marks);

  const StudioTimes._() : holds = const {}, beats = const {}, marks = const {};

  /// Reads timings [toJson] wrote.
  factory StudioTimes.fromJson(Map<String, Object?> json) {
    Map<String, Duration> read(StudioKind kind) => {
      for (final MapEntry(:key, :value)
          in ((json[kind.table] as Map?) ?? const {}).entries)
        key as String: Duration(milliseconds: (value as num).round()),
    };
    return StudioTimes(
      holds: read(StudioKind.hold),
      beats: read(StudioKind.beat),
      marks: read(StudioKind.mark),
    );
  }

  /// No timings: everything keeps the value of its code.
  static const none = StudioTimes._();

  /// How long each stage is held, by the stage's key.
  final Map<String, Duration> holds;

  /// How long each beat lasts, by the beat's key.
  final Map<String, Duration> beats;

  /// When each mark lies within its beat, by the mark's key.
  final Map<String, Duration> marks;

  /// The timings of [kind].
  Map<String, Duration> of(StudioKind kind) => switch (kind) {
    StudioKind.hold => holds,
    StudioKind.beat => beats,
    StudioKind.mark => marks,
  };

  /// Whether there are no timings at all.
  bool get isEmpty => holds.isEmpty && beats.isEmpty && marks.isEmpty;

  /// The timings as JSON: per kind's table, each key with its milliseconds.
  Map<String, Map<String, int>> toJson() => {
    for (final kind in StudioKind.values)
      kind.table: {
        for (final MapEntry(:key, :value) in of(kind).entries)
          key: value.inMilliseconds,
      },
  };

  static bool _same(Map<String, Duration> a, Map<String, Duration> b) =>
      a.length == b.length &&
      a.entries.every((entry) => b[entry.key] == entry.value);

  @override
  bool operator ==(Object other) =>
      other is StudioTimes &&
      _same(other.holds, holds) &&
      _same(other.beats, beats) &&
      _same(other.marks, marks);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(holds.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(beats.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(marks.entries.map((e) => (e.key, e.value))),
  );

  @override
  String toString() =>
      "StudioTimes(holds: $holds, beats: $beats, marks: $marks)";
}
