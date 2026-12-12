/// A stage of a slide and a time within it: where a take stands, where a
/// lint finding was seen, which picture of a contact sheet this is.
///
/// Code counts stages from 0; people and agents read them from 1, as in the
/// slide footer and on the `deck` command line. [toString] and [toJson] are
/// the one place that turns one into the other.
class Moment implements Comparable<Moment> {
  /// Creates the moment [time] into [stage].
  const Moment(this.stage, [this.time = Duration.zero]);

  /// The stage, counting from 0.
  final int stage;

  /// How long after next was pressed for [stage].
  final Duration time;

  /// [time] in seconds with two decimals, such as `1.20s`.
  String get seconds => formatSeconds(time);

  @override
  int compareTo(Moment other) => stage != other.stage
      ? stage.compareTo(other.stage)
      : time.compareTo(other.time);

  @override
  bool operator ==(Object other) =>
      other is Moment && other.stage == stage && other.time == time;

  @override
  int get hashCode => Object.hash(stage, time);

  /// The stage from 1 and the time in milliseconds.
  Map<String, Object?> toJson() => {
    "stage": stage + 1,
    "ms": time.inMilliseconds,
  };

  /// Such as `stage 2 +1.20s`.
  @override
  String toString() => "stage ${stage + 1} +$seconds";
}

/// [time] in seconds with two decimals, such as `1.20s`.
String formatSeconds(Duration time) =>
    "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";
