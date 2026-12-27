import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/takes/take.dart";
import "package:presentor_timing/src/takes/take_edit.dart";

/// A visit, or what a trim leaves of it, placed on the output clock.
@immutable
class TakeSegment {
  const TakeSegment._({
    required this.visit,
    required this.from,
    required this.to,
    required this.start,
    required this.end,
  });

  /// The visit it plays.
  final TakeVisit visit;

  /// Where it begins on the clock of the performance.
  final Duration from;

  /// Where it ends on the clock of the performance.
  final Duration to;

  /// Where it begins on the output clock.
  final Duration start;

  /// Where it ends on the output clock.
  final Duration end;

  /// Where [source] of the performance is on the output clock. Every moment
  /// is mapped from the segment's start, so rounding never adds up.
  Duration outputAt(Duration source) =>
      start + _scaled(source - from, to - from, end - start);

  /// Where [output] is on the clock of the performance.
  Duration sourceAt(Duration output) =>
      from + _scaled(output - start, end - start, to - from);

  static Duration _scaled(Duration time, Duration of, Duration onto) =>
      of == onto
      ? time
      : Duration(
          microseconds:
              time.inMicroseconds * onto.inMicroseconds ~/ of.inMicroseconds,
        );
}

/// An outcome as the edits leave it.
@immutable
class ResolvedOutcome {
  const ResolvedOutcome._(
    this.record, {
    required this.source,
    required this.output,
    required this.corrects,
  });

  /// What was accepted.
  final TakeOutcome record;

  /// When it happens on the clock of the performance.
  final Duration source;

  /// When it happens on the output clock. Before zero it already holds when
  /// the output starts; null after the output's end.
  final Duration? output;

  /// The id of the outcome it takes back, or null.
  final String? corrects;

  /// Its id.
  String get id => record.id;
}

/// Something that comes by while a take plays, on the output clock.
typedef TakeMoment = ({Duration at, TakeRecord record});

/// Where edits contradict what was recorded.
enum TakeConflictKind {
  /// An edit names something the take does not have.
  missing,

  /// A correction now comes before what it corrects.
  beforeTarget,

  /// A correction lost what it corrects.
  withoutTarget,

  /// An outcome was accepted in a visit that is cut.
  inCut,

  /// The edits leave nothing to play.
  empty,
}

/// A way out of a [TakeConflict]: the [edits] that settle it.
typedef TakeResolution = ({String label, List<TakeEdit> edits});

/// Two edits, or an edit and the recording, that cannot both hold. A take
/// with one is not exported; the editor chooses.
@immutable
class TakeConflict {
  const TakeConflict._(
    this.kind,
    this.message, {
    this.outcome,
    this.resolutions = const [],
  });

  /// What is wrong.
  final TakeConflictKind kind;

  /// What is wrong, for the editor.
  final String message;

  /// The id of the outcome it is about, or null.
  final String? outcome;

  /// The ways out, or none where only undoing the edit helps.
  final List<TakeResolution> resolutions;

  @override
  String toString() => message;
}

/// A [PerformanceTake] with edits, on an output clock that starts at zero:
/// the one answer to what plays when, for Studio and for an export.
class ResolvedTake {
  /// Resolves [take] with [edits]. A later edit of the same thing wins.
  factory ResolvedTake(
    PerformanceTake take, [
    Iterable<TakeEdit> edits = const [],
  ]) => _Resolver(take, edits).resolve();

  ResolvedTake._({
    required this.take,
    required this.segments,
    required this.outcomes,
    required this.moments,
    required this.conflicts,
  });

  /// The recording.
  final PerformanceTake take;

  /// The parts that play, in order and without gaps.
  final List<TakeSegment> segments;

  /// The outcomes that were not dropped, in the order they happen.
  final List<ResolvedOutcome> outcomes;

  /// The visits, reached cues, outcomes and cancellations that come by, in
  /// the order they do.
  final List<TakeMoment> moments;

  /// What the editor still has to settle.
  final List<TakeConflict> conflicts;

  /// How long the output lasts.
  Duration get length => segments.isEmpty ? Duration.zero : segments.last.end;

  /// The segment that plays at [output], the first or last one outside the
  /// output, or null when nothing plays.
  TakeSegment? segmentAt(Duration output) {
    if (segments.isEmpty) return null;
    var (low, high) = (0, segments.length - 1);
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      segments[middle].start <= output ? low = middle : high = middle - 1;
    }
    return segments[low];
  }

  /// The visit shown at [output] and how far into its stage it is, or null
  /// when nothing plays.
  ({TakeVisit visit, Duration within})? shownAt(Duration output) {
    final segment = segmentAt(output);
    if (segment == null) return null;
    final bounded = output < segment.start
        ? segment.start
        : output > segment.end
        ? segment.end
        : output;
    return (
      visit: segment.visit,
      within: take.withinAt(segment.visit, segment.sourceAt(bounded)),
    );
  }

  /// Every outcome that happened by [output], corrections too, in order.
  List<ResolvedOutcome> happenedBy(Duration output) => [
    for (final outcome in outcomes)
      if (outcome.output case final at? when at <= output) outcome,
  ];

  /// The outcomes that hold at [output]: they happened and nothing that
  /// happened since takes them back.
  List<ResolvedOutcome> standingAt(Duration output) {
    final happened = happenedBy(output);
    final corrected = {for (final outcome in happened) ?outcome.corrects};
    return [
      for (final outcome in happened)
        if (outcome.corrects == null && !corrected.contains(outcome.id))
          outcome,
    ];
  }

  /// The cues [segment] reached, on the output clock. Those a trim cut off
  /// before it lie before its start, so what they started goes on from as
  /// far as it was.
  List<StudioCue> cuesOf(TakeSegment segment) => [
    for (final cue in take.records.whereType<TakeCue>())
      if (cue.reached && cue.visit == segment.visit.id && cue.at < segment.to)
        (key: cue.key, kind: cue.kind, at: segment.outputAt(cue.at)),
  ];

  /// The reached cues of what plays and of what a trim cut off before it,
  /// for what goes on from one visit into the next, such as music. Those of
  /// a visit that was cut are left out.
  List<StudioCue> get cues {
    final first = segments.firstOrNull;
    if (first == null) return const [];
    return [
      for (final cue in take.records.whereType<TakeCue>())
        if (cue.reached && cue.at < first.from && cue.visit != first.visit.id)
          (key: cue.key, kind: cue.kind, at: cue.at - first.from),
      for (final segment in segments) ...cuesOf(segment),
    ];
  }
}

class _Resolver {
  _Resolver(this.take, Iterable<TakeEdit> edits) {
    for (final edit in edits) {
      switch (edit) {
        case TrimTake(:final from, :final to):
          _trim = (from: from, to: to);
        case CutVisit(:final visit):
          if (_knowsVisit(visit)) _cut.add(visit);
        case RetimeVisit(:final visit, :final length):
          if (_knowsVisit(visit)) _lengths[visit] = length;
        case MoveOutcome(:final outcome, :final to):
          if (_knowsOutcome(outcome)) {
            _moved[outcome] = _earlier(to, take.length);
          }
        case DropOutcome(:final outcome):
          if (_knowsOutcome(outcome)) _dropped.add(outcome);
        case ReplaceOutcome(:final outcome, :final result):
          if (_knowsOutcome(outcome)) _results[outcome] = result;
        case KeepOutcome(:final outcome):
          if (_knowsOutcome(outcome)) _kept.add(outcome);
        case RetargetCorrection(:final outcome, :final target):
          if (_knowsOutcome(outcome) && _knowsOutcome(target)) {
            _targets[outcome] = target;
          }
      }
    }
  }

  final PerformanceTake take;
  final _conflicts = <TakeConflict>[];
  final _segments = <TakeSegment>[];
  ({Duration from, Duration to})? _trim;
  final _cut = <String>{};
  final _lengths = <String, Duration>{};
  final _moved = <String, Duration>{};
  final _dropped = <String>{};
  final _kept = <String>{};
  final _targets = <String, String>{};
  final _results = <String, Map<String, Object?>>{};

  late final _visits = {for (final visit in take.visits) visit.id: visit};

  bool _knowsVisit(String id) =>
      _known(_visits.containsKey(id), "The visit $id");

  bool _knowsOutcome(String id) =>
      _known(take.outcomes.containsKey(id), "The outcome $id");

  bool _known(bool there, String what) {
    if (there) return true;
    _conflicts.add(
      TakeConflict._(
        TakeConflictKind.missing,
        "$what is edited and this take does not have it",
      ),
    );
    return false;
  }

  ResolvedTake resolve() {
    _place();
    if (_segments.isEmpty) {
      _conflicts.add(
        const TakeConflict._(
          TakeConflictKind.empty,
          "The edits leave nothing of the take to play",
        ),
      );
    }
    final order = {
      for (final record in take.outcomes.values) record.id: record.order,
    };
    final outcomes =
        [
          for (final record in take.outcomes.values)
            if (!_dropped.contains(record.id)) _outcome(record),
        ]..sort((a, b) {
          final bySource = a.source.compareTo(b.source);
          return bySource != 0 ? bySource : order[a.id]! - order[b.id]!;
        });
    _check(outcomes);
    return ResolvedTake._(
      take: take,
      segments: List.unmodifiable(_segments),
      outcomes: List.unmodifiable(outcomes),
      moments: List.unmodifiable(_moments(outcomes)),
      conflicts: List.unmodifiable(_conflicts),
    );
  }

  void _place() {
    var start = Duration.zero;
    for (final visit in take.visits) {
      if (_cut.contains(visit.id)) continue;
      final whole = (from: visit.at, to: take.endOf(visit));
      final from = _later(whole.from, _trim?.from ?? whole.from);
      final to = _earlier(whole.to, _trim?.to ?? whole.to);
      if (to <= from) continue;
      final length = switch (_lengths[visit.id]) {
        final length? => TakeSegment._scaled(
          to - from,
          whole.to - whole.from,
          length,
        ),
        null => to - from,
      };
      if (length <= Duration.zero) continue;
      _segments.add(
        TakeSegment._(
          visit: visit,
          from: from,
          to: to,
          start: start,
          end: start + length,
        ),
      );
      start += length;
    }
  }

  static Duration _later(Duration a, Duration b) => a > b ? a : b;
  static Duration _earlier(Duration a, Duration b) => a < b ? a : b;

  ResolvedOutcome _outcome(TakeOutcome record) {
    final source = _moved[record.id] ?? record.at;
    final result = _results[record.id];
    final edited = result == null
        ? record
        : TakeOutcome(
            order: record.order,
            at: record.at,
            id: record.id,
            visit: record.visit,
            operation: record.operation,
            result: Map.unmodifiable(result),
            origin: record.origin,
            corrects: record.corrects,
            delivery: record.delivery,
            motion: record.motion,
          );
    return ResolvedOutcome._(
      edited,
      source: source,
      output: _outputOf(source),
      corrects: _targets[record.id] ?? record.corrects,
    );
  }

  /// Where [source] is on the output clock: before zero ahead of a trim, at
  /// the seam for a moment that was cut out, and null past the end.
  Duration? _outputOf(Duration source) {
    for (final segment in _segments) {
      if (source < segment.from) {
        return segment.start == Duration.zero
            ? source - segment.from
            : segment.start;
      }
      if (source < segment.to) return segment.outputAt(source);
    }
    final last = _segments.lastOrNull;
    if (last == null || source > take.length) return null;
    return last.to == take.length && source == last.to ? last.end : null;
  }

  TakeVisit? _cutVisitAt(Duration source) {
    for (final id in _cut) {
      final visit = _visits[id]!;
      if (source >= visit.at && source < take.endOf(visit)) return visit;
    }
    return null;
  }

  void _check(List<ResolvedOutcome> outcomes) {
    final places = {
      for (final (index, outcome) in outcomes.indexed) outcome.id: index,
    };
    for (final (index, outcome) in outcomes.indexed) {
      if (_cutVisitAt(outcome.source) case final visit?
          when !_kept.contains(outcome.id) &&
              _isPlayed(outcome.source) &&
              !outcome.record.operation.startsWith("audio.") &&
              outcome.record.operation != "state.sample@1") {
        _conflicts.add(
          TakeConflict._(
            TakeConflictKind.inCut,
            "${outcome.record.operation} was accepted during ${visit.key}, "
            "which is cut",
            outcome: outcome.id,
            resolutions: [
              (
                label: "Keep its result from the cut on",
                edits: [KeepOutcome(outcome.id)],
              ),
              (label: "Leave it out", edits: [DropOutcome(outcome.id)]),
            ],
          ),
        );
      }
      final target = outcome.corrects;
      if (target == null) continue;
      final others = [
        for (final other in outcomes.take(index).toList().reversed)
          if (other.corrects == null &&
              other.id != target &&
              other.record.operation == take.outcomes[target]?.operation)
            (
              label:
                  "Correct ${other.record.operation} at "
                  "${_seconds(other.source)} instead",
              edits: <TakeEdit>[RetargetCorrection(outcome.id, other.id)],
            ),
      ].take(4);
      final leaveOut = (
        label: "Leave the correction out",
        edits: <TakeEdit>[DropOutcome(outcome.id)],
      );
      final place = places[target];
      if (place == null) {
        _conflicts.add(
          TakeConflict._(
            TakeConflictKind.withoutTarget,
            "${outcome.record.operation} corrects an outcome that is left out",
            outcome: outcome.id,
            resolutions: [leaveOut, ...others],
          ),
        );
      } else if (place > index) {
        final gap = outcome.record.at - take.outcomes[target]!.at;
        final to = outcomes[place].source + (gap.isNegative ? .zero : gap);
        _conflicts.add(
          TakeConflict._(
            TakeConflictKind.beforeTarget,
            "${outcome.record.operation} now comes before what it corrects",
            outcome: outcome.id,
            resolutions: [
              (
                label: "Move the correction along",
                edits: [MoveOutcome(outcome.id, to)],
              ),
              leaveOut,
              ...others,
            ],
          ),
        );
      }
    }
  }

  bool _isPlayed(Duration source) =>
      source >= (_trim?.from ?? Duration.zero) &&
      (_trim == null || source < _trim!.to);

  static String _seconds(Duration time) =>
      "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s";

  List<TakeMoment> _moments(List<ResolvedOutcome> outcomes) {
    final byId = {for (final outcome in outcomes) outcome.id: outcome};
    final moments = <TakeMoment>[
      for (final segment in _segments)
        if (segment.from == segment.visit.at)
          (at: segment.start, record: segment.visit),
      for (final outcome in outcomes)
        if (outcome.output case final at? when !at.isNegative)
          (at: at, record: outcome.record),
    ];
    for (final record in take.records) {
      final source = switch (record) {
        TakeCue(reached: true, :final visit) when !_cut.contains(visit) =>
          record.at,
        TakeCancel(:final target) when byId.containsKey(target) =>
          record.at + (byId[target]!.source - byId[target]!.record.at),
        _ => null,
      };
      if (source == null) continue;
      final at = _outputOf(source);
      if (at == null || at.isNegative) continue;
      moments.add((at: at, record: record));
    }
    return moments..sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : a.record.order - b.record.order;
    });
  }
}
