import "dart:collection";
import "dart:math";

import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/take.dart";

/// What a stage does once its animation ended and it waits for the press.
enum StageRest {
  /// Nothing moves: the stage shows a still picture.
  holds,

  /// Something keeps playing, such as a loop in the background.
  movesOn,
}

/// The value of a signal at one moment of a stage.
class Sample {
  /// Creates a sample of [value] at [time].
  const Sample(this.time, this.value);

  /// How long after next was pressed for the stage.
  final Duration time;

  /// The value of the signal at [time].
  final Object? value;

  /// This sample with its value as a report may show it for a deck that
  /// keeps secrets ([coveredValueOf]).
  Sample get covered => Sample(time, coveredValueOf(value));

  /// Such as `1 at 0.40s`, or `1 at start` for the moment next was pressed.
  @override
  String toString() =>
      "${_formatValue(value)} at "
      "${time == Duration.zero ? "start" : formatSeconds(time)}";
}

/// The values one named signal takes during one stage.
class Trace {
  /// Creates the trace of the signal [label] from its [samples].
  Trace(this.label, this.samples, {required this.before});

  /// The label of the signal, as named in the slide.
  final String label;

  /// The value at every sampled moment, in time order.
  final List<Sample> samples;

  /// The value just before the stage began: where the stage before left it,
  /// or its default for the first stage. A stage that sets the signal as it
  /// begins, without animating, starts from another value than this.
  final Object? before;

  /// The value at the first sampled moment, once the stage began.
  Object? get first => samples.first.value;

  /// The value at the last sample.
  Object? get last => samples.last.value;

  /// The samples whose value differs from the one before, starting from
  /// [before]: a value set as the stage began is a change at its start.
  ///
  /// Each change is one event of the signal.
  late final List<Sample> changes = [
    for (final (index, sample) in samples.indexed)
      if (sample.value != (index == 0 ? before : samples[index - 1].value))
        sample,
  ];

  /// Whether the only change is a value set as the stage began.
  bool get onlySetAtStart =>
      changes.length == 1 && changes.single.time == Duration.zero;

  /// This trace with every value as a report may show it for a deck that
  /// keeps secrets ([coveredValueOf]).
  Trace get covered => Trace(label, [
    for (final sample in samples) sample.covered,
  ], before: coveredValueOf(before));

  /// The trace as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "before": jsonValueOf(before),
    "last": jsonValueOf(last),
    "count": changes.length,
    "changes": [
      for (final change in changes.take(_listedChanges))
        {"ms": change.time.inMilliseconds, "value": jsonValueOf(change.value)},
    ],
    if (changes.length > _listedChanges)
      "moreChanges": changes.length - _listedChanges,
  };
}

/// What happens to the named signals during one stage.
class StageTrace {
  /// Creates the trace of one stage.
  StageTrace({
    required this.stage,
    required this.duration,
    required this.hold,
    required this.rest,
    required this.traces,
  });

  /// The stage, counting from 0.
  final int stage;

  /// How long the stage animates before it waits for the press.
  final Duration duration;

  /// How long past [duration] the stage was looked at, to see what keeps
  /// moving while it waits for the press.
  final Duration hold;

  /// Whether anything still moves once it animated.
  final StageRest rest;

  /// The trace of every named signal, by name.
  final Map<String, Trace> traces;

  /// How many times a signal changed during the stage, all signals together.
  int get changes =>
      traces.values.fold(0, (count, trace) => count + trace.changes.length);

  /// A line for every signal or family of signals that moves in this stage, and
  /// one that counts those that only take a value as it begins.
  List<String> get moving {
    final set = traces.values.where((trace) => trace.onlySetAtStart).length;
    final others = StageTrace(
      stage: stage,
      duration: duration,
      hold: hold,
      rest: rest,
      traces: {
        for (final MapEntry(:key, :value) in traces.entries)
          if (!value.onlySetAtStart) key: value,
      },
    );
    return [
      ...others._describeSignals(),
      if (set > 0)
        "  $set ${set == 1 ? "value is" : "values are"} only set as it begins",
    ];
  }

  /// This stage with every value as a report may show it for a deck that
  /// keeps secrets ([coveredValueOf]).
  StageTrace get covered => StageTrace(
    stage: stage,
    duration: duration,
    hold: hold,
    rest: rest,
    traces: {
      for (final MapEntry(:key, :value) in traces.entries) key: value.covered,
    },
  );

  /// The stage from 1, as a [Moment] gives it, the times in milliseconds,
  /// and every signal that changes.
  Map<String, Object?> toJson() => {
    "stage": stage + 1,
    "ms": duration.inMilliseconds,
    "holdMs": hold.inMilliseconds,
    "rest": rest.name,
    "changes": changes,
    "signals": {
      for (final MapEntry(:key, :value) in traces.entries)
        if (value.changes.isNotEmpty) key: value.toJson(),
    },
  };
}

/// What happens to a slide's named signals, stage by stage.
///
/// An event here is a change of a signal: a sampled moment at which it
/// shows another value than at the moment before, or than before its stage
/// began. [changes] counts them.
class Timeline {
  /// Creates a timeline of [stages]; [knobs] names the labels that are knobs.
  Timeline(this.stages, {this.knobs = const {}});

  /// The trace of each stage, in order.
  final List<StageTrace> stages;

  /// The names of the slide's [Knob]s, which keep the value they were given
  /// and so are not listed as [unchanged].
  final Set<String> knobs;

  /// How long the slide animates, summed over its traced stages and without
  /// the time each was looked at past its animation.
  Duration get duration =>
      stages.fold(Duration.zero, (total, stage) => total + stage.duration);

  /// How many times a signal changed, all stages and signals together.
  int get changes => stages.fold(0, (count, stage) => count + stage.changes);

  late final List<String> _labels = [
    for (final label in {for (final stage in stages) ...stage.traces.keys})
      if (!knobs.contains(label)) label,
  ]..sort();

  /// The names of the signals that keep one value through every stage,
  /// from the value they had before the slide began.
  late final List<String> unchanged = [
    for (final label in _labels)
      if (stages.every((stage) => stage.traces[label]?.changes.isEmpty ?? true))
        label,
  ];

  /// This timeline as a report may show it for a deck that keeps secrets
  /// ([Deck.secrets]): every text a signal holds in neutral words
  /// ([coveredValueOf]).
  Timeline get covered =>
      Timeline([for (final stage in stages) stage.covered], knobs: knobs);

  /// The timeline as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "ms": duration.inMilliseconds,
    "changes": changes,
    "stages": [for (final stage in stages) stage.toJson()],
    "unchanged": unchanged,
  };

  /// The timeline as lines of text: the slide's totals, then per stage how
  /// long it animates, how long past that it was looked at and whether it
  /// holds, with each signal that changes and how, and last the signals
  /// that never change.
  ///
  /// Signals whose names differ only by their numbers, such as
  /// `edge_3_end` and `edge_4_end`, are a family and share one line, so a
  /// slide with a hundred packets still reads in a few lines. A stage whose
  /// signals change just as in the stage before says so instead of
  /// repeating them.
  String toText() {
    final lines = [
      "animates ${formatSeconds(duration)} in ${stages.length} "
          "${stages.length == 1 ? "stage" : "stages"}, $changes changes",
    ];
    List<String>? previous;
    for (final stage in stages) {
      final body = stage._describeSignals();
      final same =
          previous != null && body.isNotEmpty && _sameLines(body, previous);
      lines
        ..add(
          "${stage._header}"
          "${same ? ", signals as in stage ${stage.stage}" : ""}",
        )
        ..addAll(same ? const [] : body);
      previous = body;
    }
    final unchangedNames = _unchangedNames();
    if (unchangedNames.isNotEmpty) {
      lines.addAll(_wrap("never changes: ", unchangedNames));
    }
    return lines.join("\n");
  }

  static bool _sameLines(List<String> a, List<String> b) =>
      a.length == b.length &&
      [
        for (var index = 0; index < a.length; index++) a[index] == b[index],
      ].every((same) => same);

  /// The signals that never change, one name per family: with a count when
  /// the whole family never changes, and naming the members that do not
  /// when only some of it never changes.
  List<String> _unchangedNames() {
    final still = unchanged.toSet();
    return [
      for (final MapEntry(key: name, value: labels) in _families(
        _labels,
        (label) => label,
      ).entries)
        if (labels.where(still.contains).toList() case final quiet
            when quiet.isNotEmpty)
          if (labels.length == 1)
            name
          else if (quiet.length == labels.length)
            "$name (${labels.length})"
          else if (quiet.length == 1)
            quiet.single
          else
            "$name (${quiet.length} of ${labels.length}: ${_numbers(quiet)})",
    ]..sort();
  }
}

extension on StageTrace {
  /// Such as `stage 6  animates 15.60s, looked at 15.00s more, then holds`,
  /// counting stages from 1.
  String get _header {
    final rest = switch (this.rest) {
      StageRest.holds => "then holds",
      StageRest.movesOn => "then moves on",
    };
    final looked = hold > Duration.zero
        ? "looked at ${formatSeconds(hold)} more, "
        : "";
    return "stage ${stage + 1}  animates ${formatSeconds(duration)}, "
        "$looked$rest";
  }

  /// One line per signal or family of signals that changes in this stage.
  List<String> _describeSignals() {
    final families = _families([
      for (final trace in traces.values)
        if (trace.changes.isNotEmpty) trace,
    ], (trace) => trace.label);
    final width = families.keys.fold(
      0,
      (widest, name) => max(widest, name.length),
    );
    return [
      for (final MapEntry(key: name, value: traces) in families.entries)
        "  ${name.padRight(width)}  "
            "${traces.length == 1 ? _describe(traces.single) : _describeFamily(traces)}",
    ];
  }

  String _describeFamily(List<Trace> traces) {
    String values(Object? Function(Trace trace) pick) {
      final picked = [for (final trace in traces) pick(trace)];
      if (!picked.every(_readable)) return "changing";
      final distinct = {for (final value in picked) _formatValue(value)};
      return distinct.length == 1 ? distinct.single : "various";
    }

    final changes = [for (final trace in traces) ...trace.changes];
    final fromTo =
        "${values((trace) => trace.before)} -> ${values((trace) => trace.last)}";
    if (traces.every((trace) => trace.onlySetAtStart)) {
      return "${traces.length} signals, set $fromTo at start";
    }
    final from = changes.map((change) => change.time).reduce(_earlier);
    final to = changes.map((change) => change.time).reduce(_later);
    final moving = traces
        .where((trace) => trace.changes.last.time > duration)
        .length;
    return "${traces.length} signals, $fromTo, ${changes.length} changes "
        "${_span(from, to)}${moving == 0 ? "" : ", $moving keep moving"}";
  }

  String _describe(Trace trace) {
    final changes = trace.changes;
    if (trace.onlySetAtStart) {
      return "set ${_formatValue(trace.before)} -> "
          "${_formatValue(trace.last)} at start";
    }
    final keepsMoving = changes.last.time > duration ? ", keeps moving" : "";
    final span = _span(changes.first.time, changes.last.time);
    final numbers = [
      for (final value in [trace.before, ...trace.samples.map((s) => s.value)])
        if (value case final num number) number,
    ];
    if (numbers.length == trace.samples.length + 1 && changes.length > 3) {
      final low = numbers.reduce(min);
      final high = numbers.reduce(max);
      final range =
          low == numbers.first && high == numbers.last ||
              low == numbers.last && high == numbers.first
          ? ""
          : " (${_formatValue(low)} .. ${_formatValue(high)})";
      return "${_formatValue(trace.before)} -> ${_formatValue(trace.last)}"
          "$range, ${changes.length} changes $span$keepsMoving";
    }
    if (!trace.samples.every((sample) => _readable(sample.value))) {
      return "${_formatValue(trace.before)}, ${changes.length} changes "
          "$span$keepsMoving";
    }
    final shown = changes.take(_listedChanges).join(", ");
    final more = changes.length > _listedChanges
        ? ", ${changes.length - _listedChanges} more of ${changes.length}"
        : "";
    return "${_formatValue(trace.before)} -> $shown$more$keepsMoving";
  }
}

/// Such as `0.40s-1.20s`, from a step before the first change, when it may
/// have begun, to the last.
String _span(Duration first, Duration last) {
  final from = first - _sampleStep;
  return "${formatSeconds(from < Duration.zero ? Duration.zero : from)}-"
      "${formatSeconds(last)}";
}

Duration _earlier(Duration a, Duration b) => a < b ? a : b;
Duration _later(Duration a, Duration b) => a > b ? a : b;

/// Groups [items] into families by their [label] with every number
/// replaced by `*`; a family of one keeps its own name.
Map<String, List<T>> _families<T>(
  List<T> items,
  String Function(T item) label,
) {
  final groups = <String, List<T>>{};
  for (final item in items) {
    groups
        .putIfAbsent(label(item).replaceAll(_number, "*"), () => [])
        .add(item);
  }
  return {
    for (final MapEntry(:key, :value) in groups.entries)
      value.length == 1 ? label(value.single) : key: value,
  };
}

final _number = RegExp("[0-9]+");

/// The numbers that tell the members of a family apart, such as
/// `1-4, 7, 9`, or `1/2, 3/1` when their names hold several numbers.
String _numbers(List<String> labels) {
  final numbers = [
    for (final label in labels)
      [for (final match in _number.allMatches(label)) match[0]!],
  ];
  if (numbers.any((parts) => parts.length != 1)) {
    return numbers.map((parts) => parts.join("/")).join(", ");
  }
  final sorted = [for (final parts in numbers) int.parse(parts.single)]..sort();
  final runs = <(int, int)>[];
  for (final number in sorted) {
    if (runs.lastOrNull case (final from, final to) when to + 1 == number) {
      runs.last = (from, number);
    } else {
      runs.add((number, number));
    }
  }
  return runs
      .map((run) => run.$1 == run.$2 ? "${run.$1}" : "${run.$1}-${run.$2}")
      .join(", ");
}

/// [items] after [lead], comma separated, wrapped to lines of at most
/// [_lineWidth], with the lines after the first indented.
List<String> _wrap(String lead, List<String> items) {
  final lines = [lead];
  for (final (index, item) in items.indexed) {
    final text = index < items.length - 1 ? "$item," : item;
    final line = lines.last;
    if (line == lead) {
      lines.last = "$line$text";
    } else if (line.length + 1 + text.length > _lineWidth) {
      lines.add("  $text");
    } else {
      lines.last = "$line $text";
    }
  }
  return lines;
}

/// How wide a line of a timeline's text runs at most, where it can wrap.
const _lineWidth = 96;

/// How many changes of a signal a timeline lists one by one.
const _listedChanges = 4;

/// How far apart a timeline samples a stage by default.
const _sampleStep = Duration(milliseconds: 100);

/// The named signals of a slide over time.
extension TakeProbe on Take {
  /// The value of every signal that has a debug label, by label, at the
  /// moment shown now. Signals without a label are left out, since a report
  /// cannot tell them apart; give a signal a `debugLabel` to see it here.
  Map<String, Object?> get values => _byLabel((signal, value) => value);

  /// The value every named signal of [values] starts with, before the slide
  /// sets it.
  Map<String, Object?> get _defaults =>
      _byLabel((signal, value) => signals.initialData(signal).value);

  Map<String, Object?> _byLabel(
    Object? Function(Signal<dynamic> signal, Object? value) pick,
  ) {
    final values = SplayTreeMap<String, Object?>();
    for (final MapEntry(key: signal, :value) in signals.debugValues.entries) {
      final label = signal.debugLabel;
      if (label == null) continue;
      var key = label;
      for (var copy = 2; values.containsKey(key); copy++) {
        key = "$label#$copy";
      }
      values[key] = pick(signal, value);
    }
    return values;
  }

  /// Samples every named signal every [step] through each stage, or each of
  /// [stages] when given, and on for [hold] after the stage's animation
  /// ended, to see what keeps moving while the stage waits for the press.
  ///
  /// Each stage is compared with where the stage before left its signals
  /// at the end of its animation, or with their defaults for the first
  /// stage, so a value set without animating as a stage begins shows as a
  /// change at its start. A signal that keeps moving in the background of
  /// the stage before is compared from the stage's own start instead, since
  /// where a loop stands when next is pressed is not part of the script.
  ///
  /// Leaves the take at the end of its last sample.
  Future<Timeline> timeline({
    Duration step = _sampleStep,
    Duration hold = const Duration(seconds: 2),
    Iterable<int>? stages,
  }) async {
    final traced = <StageTrace>[];
    final defaults = <String, Object?>{};
    // Where the stage before left each signal at the end of its animation,
    // and which of them kept moving after that.
    var ended = <String, Object?>{};
    var moving = <String>{};
    for (final (stage, steps) in script.indexed) {
      if (stages != null && !stages.contains(stage)) continue;
      if (stage > 0 && traced.lastOrNull?.stage != stage - 1) {
        // The stage before was not traced: look at it past its end the way
        // tracing it would, to know where it left each signal and which
        // kept moving, so this stage reads the same as in a full timeline.
        final previousEnd = script[stage - 1].duration;
        await seek(stage: stage - 1, time: previousEnd);
        ended = values;
        moving = {};
        for (final time in _times(previousEnd, hold, step)) {
          if (time <= previousEnd) continue;
          await seek(stage: stage - 1, time: time);
          for (final MapEntry(:key, :value) in values.entries) {
            if (value != ended[key]) moving.add(key);
          }
        }
      }
      final end = steps.duration;
      final times = _times(end, hold, step);
      final samples = <String, List<Sample>>{};
      var endValues = const <String, Object?>{};
      for (final time in times) {
        await seek(stage: stage, time: time);
        final now = values;
        if (time == end) endValues = now;
        for (final MapEntry(:key, :value) in now.entries) {
          samples.putIfAbsent(key, () => []).add(Sample(time, value));
        }
      }
      defaults.addAll(_defaults);
      final traces = {
        for (final MapEntry(:key, :value) in samples.entries)
          key: Trace(
            key,
            value,
            before: stage == 0
                ? defaults[key]
                : moving.contains(key)
                ? value.first.value
                : ended.containsKey(key)
                ? ended[key]
                : defaults[key],
          ),
      };
      ended = endValues;
      moving = {
        for (final trace in traces.values)
          if (trace.changes.any((change) => change.time > end)) trace.label,
      };
      traced.add(
        StageTrace(
          stage: stage,
          duration: end,
          hold: hold,
          rest: moving.isEmpty ? StageRest.holds : StageRest.movesOn,
          traces: traces,
        ),
      );
    }
    return Timeline(
      traced,
      knobs: {for (final knob in knobSettings) knob.name},
    );
  }
}

/// The moments a stage that animates until [end] is sampled at: every
/// [step] on the animator's frame grid, where taking them in order plays on
/// instead of replaying, to [hold] past [end], and [end] itself.
List<Duration> _times(Duration end, Duration hold, Duration step) => {
  for (var time = Duration.zero; time <= end + hold; time += step) time.onFrame,
  end,
}.toList()..sort();

String _formatValue(Object? value) => switch (value) {
  final double number when number == number.roundToDouble() =>
    number.toStringAsFixed(0),
  final double number => _trim(number.toStringAsFixed(3)),
  final String text => '"${_oneLine(text)}"',
  final Matrix4 matrix => _formatMatrix(matrix),
  final Offset offset =>
    "(${_formatValue(offset.dx)}, ${_formatValue(offset.dy)})",
  final Size size => "${_formatValue(size.width)}x${_formatValue(size.height)}",
  LetterRunProgress(:final tail, :final head) =>
    tail == 0
        ? _formatValue(head)
        : "${_formatValue(tail)}..${_formatValue(head)}",
  _ => _oneLine(
    "$value",
  ).replaceAllMapped(RegExp("Instance of '([^']*)'"), (match) => match[1]!),
};

/// Whether a value of this kind reads well in a report, as opposed to an
/// object whose text says little more than its type.
bool _readable(Object? value) => switch (value) {
  null || num() || bool() || String() || Enum() => true,
  Matrix4() || Offset() || Size() || Color() || LetterRunProgress() => true,
  _ => false,
};

String _formatMatrix(Matrix4 matrix) {
  final translation = matrix.getTranslation();
  final scale = matrix.getMaxScaleOnAxis();
  final parts = [
    if (scale != 1) "scale ${_formatValue(scale)}",
    if (translation.x != 0 || translation.y != 0)
      "move ${_formatValue(translation.x)},${_formatValue(translation.y)}",
  ];
  return parts.isEmpty ? "identity" : parts.join(" ");
}

String _oneLine(String text) {
  final line = text.replaceAll(RegExp(r"\s+"), " ").trim();
  return line.length <= 48 ? line : "${line.substring(0, 45)}...";
}

String _trim(String number) =>
    number.replaceFirst(RegExp(r"0+$"), "").replaceFirst(RegExp(r"\.$"), "");

/// [value], what a signal held, as a report may show it while the secrets of
/// its deck are hidden: a text in neutral words ([StandInText.standIn]),
/// since a signal can hold what a [Secret] shows, and anything else as it
/// is.
Object? coveredValueOf(Object? value) => switch (value) {
  final String text => text.standIn,
  _ => value,
};

/// [value], what a signal held, as JSON shows it: a number to four decimals,
/// and anything JSON has no form for as its text.
Object? jsonValueOf(Object? value) => switch (value) {
  null || bool() || int() || String() => value,
  // JSON has no infinity and no NaN, so those read as their names.
  final double number when !number.isFinite => number.toString(),
  final double number => double.parse(number.toStringAsFixed(4)),
  _ => value.toString(),
};
