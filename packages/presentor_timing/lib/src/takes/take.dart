import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/studio_layer.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/takes/take_json.dart";

/// How a performance came to a stage.
enum VisitEntry {
  /// The take started there.
  start,

  /// Next was pressed, or the talk played on.
  next,

  /// The presenter went back to look at something earlier, setting the visit
  /// before it aside.
  back,

  /// The visit that was set aside went on where it was left.
  resume,

  /// The stage shown was played anew.
  restart,

  /// The presenter jumped there.
  jump,

  /// The presentation was made anew, such as after a hot reload.
  reload,
}

/// Who caused an accepted outcome.
enum TakeOrigin {
  /// The presenter.
  presenter,

  /// Someone in the audience.
  audience,

  /// A script of the talk.
  script,

  /// Something outside the talk, such as a server.
  external,
}

/// What a take pins to be played again later: the talk as it was when the
/// performance started.
@immutable
class TakeManifest {
  /// Pins a performance of the talk [talk], titled [title].
  const TakeManifest({
    required this.id,
    required this.talk,
    required this.title,
    required this.started,
    required this.slides,
    required this.played,
    required this.studio,
    this.library = const [],
    this.initial = const {},
  });

  /// Reads what [toJson] wrote.
  ///
  /// Throws a [FormatException] for anything else.
  factory TakeManifest.fromJson(Object? value) {
    final json = TakeJson.of(value, "The manifest");
    final id = json.read<String>("id");
    if (!isId(id)) throw FormatException('"$id" cannot be the id of a take');
    final started = DateTime.tryParse(json.read<String>("started"));
    if (started == null) throw const FormatException('"started" is no date');
    return TakeManifest(
      id: id,
      talk: json.read("talk"),
      title: json.read("title"),
      started: started,
      slides: List.unmodifiable(json.strings("slides")),
      played: _checked(
        "played",
        () => Overrides.fromJson(json.object("played").json),
      ),
      studio: _checked(
        "studio",
        () => StudioLayer.fromJson(json.object("studio").json),
      ),
      library: List.unmodifiable(json.strings("library")),
      initial: Map.unmodifiable(json.object("initial").json),
    );
  }

  /// Older readers of these parts throw whatever a cast throws, which a
  /// damaged file must not.
  static T _checked<T>(String name, T Function() read) {
    try {
      return read();
    } on FormatException {
      rethrow;
      // ignore: avoid_catching_errors
    } on TypeError catch (error) {
      throw FormatException('"$name" does not read: $error');
      // ignore: avoid_catching_errors
    } on ArgumentError catch (error) {
      throw FormatException('"$name" does not read: $error');
    }
  }

  static final _id = RegExp(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,79}$");

  /// Whether [text] can be the id of a take: it names a folder too, so it
  /// holds only letters, digits, dashes and underscores.
  static bool isId(String text) => _id.hasMatch(text);

  /// The take's own id.
  final String id;

  /// The id of the talk that was performed.
  final String talk;

  /// The title of the talk then.
  final String title;

  /// When the performance started, by the wall clock.
  final DateTime started;

  /// The ids of the talk's slides then, in order.
  final List<String> slides;

  /// The values the talk played with in place of those of its code.
  final Overrides played;

  /// The talk's studio layer then, with the hash of every sound it plays.
  final StudioLayer studio;

  /// The hashes of the sound library then, sorted.
  final List<String> library;

  /// What each source of outcomes held when the take started, by its name.
  final Map<String, Object?> initial;

  /// This manifest as JSON, for [TakeManifest.fromJson].
  Map<String, Object?> toJson() => {
    "id": id,
    "talk": talk,
    "title": title,
    "started": started.toUtc().toIso8601String(),
    "slides": slides,
    "played": played.toJson(),
    "studio": studio.toJson(),
    "library": library,
    "initial": initial,
  };
}

/// One thing that happened in a performance, in the [order] it happened.
@immutable
sealed class TakeRecord {
  const TakeRecord({required this.order, required this.at});

  /// Reads what [toJson] wrote.
  ///
  /// Throws a [FormatException] for anything else, such as a kind of record
  /// of a newer Presentor.
  factory TakeRecord.fromJson(Object? value) {
    final json = TakeJson.of(value, "A record");
    final order = json.read<int>("order");
    if (order < 1) throw const FormatException('"order" starts at 1');
    final at = json.time("atUs");
    return switch (json.read<String>("type")) {
      "visit" => TakeVisit(
        order: order,
        at: at,
        id: json.read("visit"),
        key: json.read("key"),
        slide: json.index("slide"),
        stage: json.index("stage"),
        within: json.time("withinUs"),
        entry: json.choice("entry", VisitEntry.values),
        resumes: json.maybe("resumes"),
      ),
      "local" => TakeLocal(
        order: order,
        at: at,
        visit: json.read("visit"),
        within: json.time("withinUs"),
        running: json.read("running"),
        held: json.maybe("held") ?? false,
      ),
      "cue" => TakeCue(
        order: order,
        at: at,
        visit: json.read("visit"),
        key: json.read("key"),
        kind: json.choice("kind", StudioKind.values),
        reached: json.read("reached"),
      ),
      "outcome" => TakeOutcome(
        order: order,
        at: at,
        id: json.read("id"),
        visit: json.read("visit"),
        operation: TakeOutcome.checkOperation(json.read("operation")),
        result: Map.unmodifiable(json.object("result").json),
        origin: json.choice("origin", TakeOrigin.values),
        corrects: json.maybe("corrects"),
        delivery: json.maybe("delivery"),
        motion: json.json["motion"] == null
            ? null
            : Map.unmodifiable(json.object("motion").json),
      ),
      "cancel" => TakeCancel(
        order: order,
        at: at,
        target: json.read("target"),
        reason: json.read("reason"),
      ),
      "pause" => TakePause(order: order, at: at, paused: json.read("paused")),
      "liveOnly" => TakeLiveOnly(order: order, at: at, what: json.read("what")),
      "end" => TakeEnd(order: order, at: at),
      final type => throw FormatException('Unknown kind of record "$type"'),
    };
  }

  /// Its place among all records, from 1. It decides between records at the
  /// same moment.
  final int order;

  /// When it happened on the clock of the performance.
  final Duration at;

  /// This record as JSON, for [TakeRecord.fromJson].
  Map<String, Object?> toJson() => {
    "type": _type,
    "order": order,
    "atUs": at.inMicroseconds,
    ..._fields,
  };

  String get _type;

  Map<String, Object?> get _fields;

  @override
  String toString() => "${toJson()}";
}

extension on TakeJson {
  int index(String name) {
    final value = read<int>(name);
    if (value < 0) throw FormatException('"$name" is negative');
    return value;
  }
}

/// The performance came to a stage. Coming back later is a visit of its own.
final class TakeVisit extends TakeRecord {
  /// The visit [id] of the stage [key].
  const TakeVisit({
    required super.order,
    required super.at,
    required this.id,
    required this.key,
    required this.slide,
    required this.stage,
    required this.within,
    required this.entry,
    this.resumes,
  });

  /// The id of this visit within the take, such as `v7`.
  final String id;

  /// The key of the stage, which stays when slides move.
  final String key;

  /// The slide then, from 0.
  final int slide;

  /// The stage of the slide then, from 0.
  final int stage;

  /// How far into the stage the visit began: at its end after a jump.
  final Duration within;

  /// How the performance came here.
  final VisitEntry entry;

  /// The id of the visit that goes on here, for [VisitEntry.resume].
  final String? resumes;

  @override
  String get _type => "visit";

  @override
  Map<String, Object?> get _fields => {
    "visit": id,
    "key": key,
    "slide": slide,
    "stage": stage,
    "withinUs": within.inMicroseconds,
    "entry": entry.name,
    "resumes": ?resumes,
  };
}

/// The local time of a visit stopped, went on or was brought forward.
final class TakeLocal extends TakeRecord {
  /// The stage of [visit] was [within] its time, which is [running] or not,
  /// such as while the whole talk was [held].
  const TakeLocal({
    required super.order,
    required super.at,
    required this.visit,
    required this.within,
    required this.running,
    this.held = false,
  }) : assert(!(running && held), "Nothing runs while the talk is held");

  /// The id of the visit.
  final String visit;

  /// How far into the stage the visit was.
  final Duration within;

  /// Whether the stage's time went on from here.
  final bool running;

  /// Whether the whole talk stood still from here, until the next [TakeLocal]
  /// or visit, since the slide could not show yet what plays. What played
  /// beside the stage, such as a celebration, stood still too.
  ///
  /// A take of before this was recorded says nothing of it and reads as one
  /// that was never held.
  final bool held;

  @override
  String get _type => "local";

  @override
  Map<String, Object?> get _fields => {
    "visit": visit,
    "withinUs": within.inMicroseconds,
    "running": running,
    if (held) "held": true,
  };
}

/// A stage, beat or mark came by, or was cut before it did.
final class TakeCue extends TakeRecord {
  /// The cue [key] of [visit], [reached] or cut.
  const TakeCue({
    required super.order,
    required super.at,
    required this.visit,
    required this.key,
    required this.kind,
    required this.reached,
  });

  /// The id of the visit.
  final String visit;

  /// The cue's key, with the rounds of its loops.
  final String key;

  /// What it is.
  final StudioKind kind;

  /// Whether it played. A cut cue was due and never came.
  final bool reached;

  @override
  String get _type => "cue";

  @override
  Map<String, Object?> get _fields => {
    "visit": visit,
    "key": key,
    "kind": kind.name,
    "reached": reached,
  };
}

/// An operation that was accepted, with what it decided. A take plays the
/// decision back and never decides again.
final class TakeOutcome extends TakeRecord {
  /// The outcome [id] of [operation].
  const TakeOutcome({
    required super.order,
    required super.at,
    required this.id,
    required this.visit,
    required this.operation,
    required this.result,
    required this.origin,
    this.corrects,
    this.delivery,
    this.motion,
  });

  static final _operation = RegExp(r"^[a-z][A-Za-z0-9._-]*@[1-9][0-9]*$");

  /// [operation] when it is a name and a version, such as `award@1`.
  ///
  /// Throws a [FormatException] otherwise.
  static String checkOperation(String operation) =>
      _operation.hasMatch(operation)
      ? operation
      : throw FormatException(
          'An operation is a name and a version such as "award@1", not '
          '"$operation"',
        );

  /// The outcome's own id, such as `take1/2`. Two equal results are two
  /// outcomes.
  final String id;

  /// The visit it was accepted in.
  final String visit;

  /// The operation and its version, such as `award@1`.
  final String operation;

  /// What was decided. It may name people, so it stays on this computer.
  final Map<String, Object?> result;

  /// Who caused it.
  final TakeOrigin origin;

  /// The id of the outcome it takes back, or null.
  final String? corrects;

  /// What names the request it answers, so a retry is not a second outcome.
  final String? delivery;

  /// The motion it started, with the choices made for it, or null.
  final Map<String, Object?>? motion;

  /// This outcome with [result] in place of what was decided.
  TakeOutcome withResult(Map<String, Object?> result) => TakeOutcome(
    order: order,
    at: at,
    id: id,
    visit: visit,
    operation: operation,
    result: Map.unmodifiable(result),
    origin: origin,
    corrects: corrects,
    delivery: delivery,
    motion: motion,
  );

  @override
  String get _type => "outcome";

  @override
  Map<String, Object?> get _fields => {
    "id": id,
    "visit": visit,
    "operation": operation,
    "result": result,
    "origin": origin.name,
    "corrects": ?corrects,
    "delivery": ?delivery,
    "motion": ?motion,
  };
}

/// What an outcome started was stopped. The outcome itself holds.
final class TakeCancel extends TakeRecord {
  /// The motion of [target] stopped, for [reason].
  const TakeCancel({
    required super.order,
    required super.at,
    required this.target,
    required this.reason,
  });

  /// The id of the outcome whose motion stopped.
  final String target;

  /// Why, in a word or a line.
  final String reason;

  @override
  String get _type => "cancel";

  @override
  Map<String, Object?> get _fields => {"target": target, "reason": reason};
}

/// The presenter paused the talk's clock, or let it go on.
final class TakePause extends TakeRecord {
  /// The clock was [paused] or went on.
  const TakePause({
    required super.order,
    required super.at,
    required this.paused,
  });

  /// Whether it was paused.
  final bool paused;

  @override
  String get _type => "pause";

  @override
  Map<String, Object?> get _fields => {"paused": paused};
}

/// Something a take cannot play back from here on.
final class TakeLiveOnly extends TakeRecord {
  /// [what] was only there live.
  const TakeLiveOnly({
    required super.order,
    required super.at,
    required this.what,
  });

  /// What a take lacks, as a line for the editor.
  final String what;

  @override
  String get _type => "liveOnly";

  @override
  Map<String, Object?> get _fields => {"what": what};
}

/// The recording was stopped. A take without one was interrupted.
final class TakeEnd extends TakeRecord {
  /// The recording stopped.
  const TakeEnd({required super.order, required super.at});

  @override
  String get _type => "end";

  @override
  Map<String, Object?> get _fields => const {};
}

/// The recording of one performance. It never changes; edits live in a
/// `TakeBranch`.
@immutable
class PerformanceTake {
  /// The take of [records], in order, as [readTakeLog] checked them.
  PerformanceTake(this.manifest, Iterable<TakeRecord> records)
    : records = List.unmodifiable(records);

  /// The talk as it was performed.
  final TakeManifest manifest;

  /// Everything that happened, in order.
  final List<TakeRecord> records;

  /// The take's id.
  String get id => manifest.id;

  /// How long it lasts: until its last record.
  Duration get length => records.isEmpty ? Duration.zero : records.last.at;

  /// Whether the recording was stopped, rather than cut off.
  bool get isClosed => records.lastOrNull is TakeEnd;

  /// The visits, in the order they were made.
  late final List<TakeVisit> visits = List.unmodifiable(
    records.whereType<TakeVisit>(),
  );

  /// The accepted outcomes, by id, in the order they were accepted.
  late final Map<String, TakeOutcome> outcomes = Map.unmodifiable({
    for (final outcome in records.whereType<TakeOutcome>()) outcome.id: outcome,
  });

  late final Map<String, List<TakeLocal>> _locals = () {
    final byVisit = <String, List<TakeLocal>>{};
    for (final local in records.whereType<TakeLocal>()) {
      (byVisit[local.visit] ??= []).add(local);
    }
    return byVisit;
  }();

  /// When [visit] ended on the clock of the performance.
  Duration endOf(TakeVisit visit) {
    final next = visits.indexOf(visit) + 1;
    return next < visits.length ? visits[next].at : length;
  }

  /// From when to when the whole talk stood still ([TakeLocal.held]), in
  /// order.
  late final List<({Duration from, Duration to})> _holds = () {
    final holds = <({Duration from, Duration to})>[];
    Duration? since;
    void endAt(Duration at) {
      if (since case final from?) holds.add((from: from, to: at));
      since = null;
    }

    for (final record in records) {
      if (record is! TakeVisit && record is! TakeLocal) continue;
      endAt(record.at);
      if (record case TakeLocal(held: true, :final at)) since = at;
    }
    endAt(length);
    return holds;
  }();

  /// How much of the time between [from] and [to] of the performance the talk
  /// went on: all of it but what it was held ([TakeLocal.held]).
  Duration playedBetween(Duration from, Duration to) {
    var played = to - from;
    for (final hold in _holds) {
      final start = hold.from > from ? hold.from : from;
      final end = hold.to < to ? hold.to : to;
      if (end > start) played -= end - start;
    }
    return played;
  }

  /// How far into its stage [visit] was at [at] of the performance. It
  /// stands still where the stage rested or the talk was held.
  Duration withinAt(TakeVisit visit, Duration at) {
    var (from, within, running) = (visit.at, visit.within, true);
    for (final local in _locals[visit.id] ?? const <TakeLocal>[]) {
      if (local.at > at) break;
      (from, within, running) = (local.at, local.within, local.running);
    }
    return running && at > from ? within + (at - from) : within;
  }

  /// When [visit] was [within] into its stage, the other way around from
  /// [withinAt]: before the visit began when it came in further than that,
  /// and null when it never got there.
  Duration? momentOf(TakeVisit visit, Duration within) {
    if (within <= visit.within) return visit.at - (visit.within - within);
    var (from, start, running) = (visit.at, visit.within, true);
    final locals = _locals[visit.id] ?? const <TakeLocal>[];
    for (final (:at, :next) in [
      for (final local in locals) (at: local.at, next: local),
      (at: endOf(visit), next: null),
    ]) {
      final passed = within - start;
      if (passed == Duration.zero) return from;
      if (running && !passed.isNegative && passed <= at - from) {
        return from + passed;
      }
      if (next == null) break;
      (from, start, running) = (next.at, next.within, next.running);
    }
    return null;
  }
}
