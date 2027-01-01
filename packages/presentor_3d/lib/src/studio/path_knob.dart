import "dart:convert";
import "dart:math";

import "package:flutter/foundation.dart" show listEquals;
import "package:material_ui/material_ui.dart" hide Matrix4;
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/path_map.dart";
import "package:presentor_3d/src/studio/space_handle.dart";

/// What Studio changes of the path the camera of [space] takes.
class PathKnob extends Knob<PathEdits> implements TimelineControl {
  /// Creates the knob of [space], whose camera goes along [path].
  ///
  /// Throws an [ArgumentError] when a leg of it has no [ShotLeg.id].
  PathKnob(this.space, String name, ShotPath path, {super.label})
    : super(name, const PathEdits(), kind: PathKind(space, path)) {
    path.checkIds();
  }

  /// The space whose camera it is.
  final Space space;

  @override
  Widget buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      SpaceHandle(
        space: space,
        signal: space.camera,
        knob: this,
        builder: (context, look, isChosen) =>
            PathHandle(space, edit.of(this), look, isChosen: isChosen),
      );

  @override
  KnobTrack? trackOf(SignalReader read, KnobEdit<KnobValues> edit) {
    final moment = read(space.camera).moment;
    if (moment == null) return null;
    final path = moment.path.code;
    final names = path.names;
    final mine = edit.of(this);
    final nearest = moment.nearest;
    return KnobTrack(
      clock: _seconds,
      chosen: nearest == 0 ? null : nearest - 1,
      looksAt: (leg) => path.edited(mine.value).fullestOf(leg),
      spans: [
        for (var leg = 0; leg < path.legs.length; leg++)
          mine.part(
            (edits) => path.edited(edits).spanOf(leg),
            (edits, span) => path.timed(edits, leg, span),
            label: names[leg + 1],
          ),
      ],
    );
  }

  late final _seconds = Signal.derived(
    (signals) => signals.read(space.camera).moment?.seconds ?? 0,
    initialValue: 0.0,
    debugLabel: "$name seconds",
  );
}

/// When the ways of a path begin and end, as Studio shows and changes it.
extension PathTimes on ShotPath {
  /// From when to when the way [leg] takes.
  KnobSpan spanOf(int leg) =>
      KnobSpan(legs[leg].start, legs[leg].start + legs[leg].length);

  /// The second at which there is most of the shot of [leg] in the picture.
  double fullestOf(int leg) {
    final span = spanOf(leg);
    const steps = 60;
    var (best, most) = (span.end, 0.0);
    for (var step = 0; step <= steps; step++) {
      final at = span.start + (span.end - span.start) * step / steps;
      final share = sharesAt(at)[leg + 1];
      if (share > most + 1e-3) (best, most) = (at, share);
    }
    return best;
  }

  /// [edits] with [leg] going on in [span]. It does not leave before the way
  /// before it does, nor after the one that comes next.
  PathEdits timed(PathEdits edits, int leg, KnobSpan span) {
    final now = edited(edits);
    final before = now.spanOf(leg);
    final start = span.start.clamp(
      leg == 0 ? double.negativeInfinity : now.legs[leg - 1].start,
      leg == legs.length - 1 ? double.infinity : now.legs[leg + 1].start,
    );
    final isMoved =
        (span.end - span.start - before.end + before.start).abs() < 1e-6;
    final length = isMoved
        ? before.end - before.start
        : max(ShotPath.shortest, span.end - start);
    double short(double value) => (value * 100).roundToDouble() / 100;
    final id = legs[leg].id!;
    return edits.having(
      id,
      edits
          .of(id)
          .copyWith(
            start: short(start - legs[leg].start),
            length: short(length - legs[leg].length),
          ),
    );
  }
}

extension on KnobSpan {
  /// Whether it is [other], but for what is lost in counting.
  bool _isAt(KnobSpan other) =>
      (start - other.start).abs() < 1e-6 && (end - other.end).abs() < 1e-6;
}

/// How two changes of one path meet, where its ways go on at [times].
///
/// Two shots that both keep their place in the picture can still be in the way
/// of each other in time: a shot does not leave before the one it comes after.
/// Where the two cannot both go on when they were put, the times are one thing
/// to choose, and everything else of the shots still goes together.
class PathRule extends PartsRule {
  /// The rule of [path], with nothing of it but its times.
  PathRule(ShotPath path)
    : this._([
        for (final ShotLeg(:id, :start, :length) in path.legs)
          (id: id!, start: start, length: length),
      ]);

  const PathRule._(this.times);

  /// When each way of the path begins and how long it takes, in order.
  final List<({String id, double start, double length})> times;

  @override
  ({Map<String, Object?> ours, Map<String, Object?> theirs}) meet(
    Map<String, Object?> was,
    Map<String, Object?> ours,
    Map<String, Object?> theirs,
  ) {
    final met = super.meet(was, ours, theirs);
    final List<PathEdits> read;
    try {
      read = [
        was,
        ours,
        theirs,
        met.ours,
        met.theirs,
      ].map(PathEdits.fromJson).toList();
    } on FormatException {
      return (ours: ours, theirs: theirs);
    }
    final [before, mine, other, one, two] = read;
    final apart = {
      for (final id in {...one.byId.keys, ...two.byId.keys})
        if (one.of(id) != two.of(id)) id,
    };
    if (_keeps(one, before, mine, other, apart) &&
        _keeps(two, before, other, mine, apart)) {
      return met;
    }
    return (
      ours: _timedAs(one, mine).toJson(),
      theirs: _timedAs(two, other).toJson(),
    );
  }

  /// Whether [met] has every way go on when [first] and [second] have it, who
  /// both changed [was]: each where it was moved to, and the ways of [apart],
  /// by their ids, as [first] has them.
  bool _keeps(
    PathEdits met,
    PathEdits was,
    PathEdits first,
    PathEdits second,
    Set<String> apart,
  ) {
    const nowhere = Shot.page();
    final path = ShotPath(nowhere, [
      for (final (:id, :start, :length) in times)
        ShotLeg(start, length, nowhere, id: id),
    ]);
    final [now, before, one, other] = [
      for (final edits in [met, was, first, second]) path.edited(edits),
    ];
    return times.indexed.every((it) {
      final (at, (:id, start: _, length: _)) = it;
      final span = one.spanOf(at);
      final asked = apart.contains(id) || !span._isAt(before.spanOf(at))
          ? span
          : other.spanOf(at);
      return now.spanOf(at)._isAt(asked);
    });
  }

  /// [edits] with every way going on when [timed] has it.
  PathEdits _timedAs(PathEdits edits, PathEdits timed) =>
      times.fold(edits, (all, leg) {
        final LegEdit(:start, :length) = timed.of(leg.id);
        return all.having(
          leg.id,
          all.of(leg.id).copyWith(start: start, length: length),
        );
      });

  @override
  bool operator ==(Object other) =>
      other is PathRule && listEquals(other.times, times);

  @override
  int get hashCode => Object.hashAll(times);
}

/// Changes a path from what its camera shows at one moment.
class PathTool {
  /// Creates the tool for [moment] in [view].
  PathTool(this.view, this.moment) : at = moment.nearest;

  /// The space that shows the path.
  final RenderSpace view;

  /// The moment.
  final PathMoment moment;

  /// The shot that is changed: the one there is most of.
  final int at;

  /// With so little of a shot in the picture the shot would go much further
  /// than what is dragged.
  static const _least = .4;

  /// The id of that shot.
  String get id => moment.path.ids[at]!;

  /// [from] with the camera showing now what [change] makes of its picture.
  PathEdits made(PathEdits from, Sight Function(Sight now) change) {
    final code = moment.path.code;
    final path = code.edited(from);
    final now = view.sightOf(path.placeAt(moment.seconds));
    final share = max(_least, path.sharesAt(moment.seconds)[at]);
    final shot = view.sightOf(path.shots[at]);
    return from.having(
      id,
      LegEdit.between(
        view.sightOf(code.shots[at]),
        shot.plusWay(now, change(now), 1 / share),
        timed: from.of(id),
      ),
    );
  }

  /// The part of the path that is told of now: from the way before the one to
  /// this shot until the camera is at the next. Farther along it can be
  /// anywhere, and its way there would only cross the one that is looked at.
  KnobSpan get nearby {
    final path = moment.path;
    if (path.legs.isEmpty) return KnobSpan(moment.seconds, moment.seconds);
    return KnobSpan(
      path.spanOf(max(0, at - 2)).start,
      path.spanOf(min(path.legs.length - 1, at)).end,
    );
  }

  /// Where the camera is at the second [seconds] of the path of now, as the
  /// space has it.
  Sight sightAt(double seconds) =>
      view.sightOf(moment.seen(moment.path.placeAt(seconds)));
}

/// The changes of a path, and the control that shows the shot of now.
class PathKind extends KnobKind<PathEdits> with PartsKind<PathEdits> {
  /// Creates the kind for the camera of [space], which goes along [path].
  const PathKind(this.space, this.path);

  /// The space.
  final Space space;

  /// The path as the code gives it to Studio, for what its shots are called.
  final ShotPath path;

  @override
  PathEdits load(Object saved) => PathEdits.fromJson(saved);

  @override
  Map<String, Object?> save(PathEdits value) => value.toJson();

  /// The times are those of the path the slide shows, which a change is made
  /// on. They can be others than where the code gives the path to Studio, for a
  /// path that is worked out anew as the slide goes on.
  @override
  PartsRule ruleIn(SignalReader? read) {
    final shown = read?.call(space.camera).moment?.path.code;
    return PathRule(shown != null && shown.hasShotsOf(path) ? shown : path);
  }

  @override
  String show(PathEdits value) {
    if (value.byId.isEmpty) return "Talk default";
    return [
      for (final MapEntry(key: id, value: edit) in value.byId.entries)
        "${_nameOf(id)}: ${edit.words}",
    ].join("; ");
  }

  /// What the shot with [id] is called, so that no two shots read the same:
  /// with the id where another shot is called the same or the name has signs
  /// that stand for something here, and only the id where the code has no such
  /// shot any more.
  String _nameOf(String id) {
    final at = path.ids.indexOf(id);
    if (at < 0) return "${id._asWord} (no longer in the talk)";
    final name = path.names[at];
    final isAlone = path.names.where((it) => it == name).length == 1;
    return isAlone && !name.contains(RegExp('[(":;]'))
        ? name
        : "$name (${id._asWord})";
  }

  @override
  Widget control(BuildContext context, KnobEdit<PathEdits> edit) =>
      ConsumerBuilder(
        builder: (context, ref) {
          final moment = ref.watch(space.camera).moment;
          if (moment == null) return const SizedBox.shrink();
          return _Shown(
            space,
            builder: (view) => PathControl(view, edit, moment),
          );
        },
      );
}

extension on double {
  /// It with every digit that a change made in Studio can have.
  String get _short {
    final text = toStringAsFixed(6);
    if (!text.contains(".")) return text;
    return text.replaceFirst(RegExp(r"\.?0+$"), "");
  }

  /// It in full behind what shows less of it, for a file changed by hand.
  String get _rest => double.parse(_short) == this ? "" : " ($this)";
}

extension on String {
  /// It as the file has it, in quotes when it is no plain word.
  String get _asWord =>
      RegExp(r"^[\w-]+$").hasMatch(this) ? this : jsonEncode(this);
}

extension on LegEdit {
  /// What it changes, in the words of the settings of a shot, and as the file
  /// has it where this version of Presentor knows nothing of it.
  String get words => [
    for (final (label, change, unit, saved) in [
      ("Starts", start, " s", start),
      ("Lasts", length, " s", length),
      ("Right", aside, " ×", aside),
      ("Up", up, " ×", up),
      ("Back", back, " ×", back),
      ("Turn", -turn, "°", turn),
      ("Tilt", tilt, "°", tilt),
      ("Lean", lean, "°", lean),
      ("Distance", far - 1, " ×", far),
      ("Lens", lens, "°", lens),
    ])
      if (change != 0)
        "$label ${change > 0 ? "+" : ""}${change._short}$unit${saved._rest}",
    for (final MapEntry(:key, :value) in unread.entries)
      "${key._asWord} ${jsonEncode(value)}",
    if (this == const LegEdit()) "no change",
  ].join(", ");
}

/// What [builder] builds once the slide shows [space], which it may do only
/// some frames after its settings are there.
class _Shown extends StatefulWidget {
  const _Shown(this.space, {required this.builder});

  final Space space;
  final Widget Function(RenderSpace view) builder;

  @override
  State<_Shown> createState() => _ShownState();
}

class _ShownState extends State<_Shown> {
  static const _patience = 3;

  int _waited = 0;

  @override
  Widget build(BuildContext context) {
    final view = RenderSpace.showing(
      widget.space,
      Presentation.signalsOf(context),
    );
    if (view != null && view.hasSize) {
      _waited = 0;
      return widget.builder(view);
    }
    if (_waited++ < _patience) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    return const SizedBox.shrink();
  }
}

/// Changes the shot of now, below a map of the way of the camera.
class PathControl extends StatelessWidget {
  /// Creates the control of [edit] at [moment].
  const PathControl(this.view, this.edit, this.moment, {super.key});

  /// The space on the slide.
  final RenderSpace view;

  /// The changes.
  final KnobEdit<PathEdits> edit;

  /// Where on the path the camera is.
  final PathMoment moment;

  static const _seconds = NumberKind(step: .05, unit: " s");
  static const _turn = NumberKind(min: -90, max: 90, step: .5, unit: "°");
  static const _lean = NumberKind(min: -30, max: 30, step: .5, unit: "°");
  static const _far = NumberKind(min: .2, max: 3, step: .01, unit: " ×");
  static const _lens = NumberKind(min: 4, max: 120, step: .5, unit: "°");

  @override
  Widget build(BuildContext context) {
    final at = moment.nearest;
    final code = moment.path.code;
    KnobEdit<LegEdit> of(String id, String label) => edit.part(
      (edits) => edits.of(id),
      (edits, of) => edits.having(id, of),
      label: label,
    );
    final shot = of(code.ids[at]!, code.names[at]);
    Widget line(
      String label,
      double Function(LegEdit edit) read,
      Map<String, double> Function(double value) write,
      KnobKind<double> kind,
    ) => KnobControl(
      shot.part(
        read,
        (of, value) => LegEdit.fromJson({...of.toJson(), ...write(value)}),
        label: label,
        kind: kind,
      ),
      beside: true,
    );
    KnobEdit<double> time(String label, {required bool isStart}) => edit.part(
      (edits) {
        final span = code.edited(edits).spanOf(at - 1);
        return isStart ? span.start : span.end - span.start;
      },
      (edits, value) {
        final span = code.edited(edits).spanOf(at - 1);
        return code.timed(
          edits,
          at - 1,
          isStart
              ? KnobSpan(value, value + span.end - span.start)
              : KnobSpan(span.start, span.start + value),
        );
      },
      label: label,
      kind: _seconds,
    );
    final lens = view.sightOf(code.shots[at]).lens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        PathMap(view, edit, moment),
        KnobControl(
          shot,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              if (at > 0) ...[
                KnobControl(time("Starts at", isStart: true), beside: true),
                KnobControl(time("Lasts", isStart: false), beside: true),
              ],
              line("Turn", (it) => -it.turn, (to) => {"turn": -to}, _turn),
              line("Tilt", (it) => it.tilt, (to) => {"tilt": to}, _turn),
              line("Lean", (it) => it.lean, (to) => {"lean": to}, _lean),
              line("Distance", (it) => it.far, (to) => {"far": to}, _far),
              line(
                "Lens",
                (it) => lens + it.lens,
                (to) => {"lens": to - lens},
                _lens,
              ),
            ],
          ),
        ),
        for (final id in code.lostIn(edit.value))
          KnobControl(
            of(id, id),
            child: Text(
              "These changes are saved, but no shot of this path has the id "
              '"$id". They change nothing until one has it again.',
              style: 12.0.chrome(color: StudioColors.problem),
            ),
          ),
      ],
    );
  }
}

/// Looks around, moves and turns the camera of a path from what it shows now,
/// with its way ahead drawn in the picture.
class PathHandle extends StatelessWidget {
  /// Creates the handle of the path of [space], which [edit] changes.
  const PathHandle(
    this.space,
    this.edit,
    this.look, {
    required this.isChosen,
    super.key,
  });

  /// The space.
  final Space space;

  /// The changes.
  final KnobEdit<PathEdits> edit;

  /// How the space lies on the slide.
  final SpaceLook look;

  /// Whether to show the way of the camera.
  final bool isChosen;

  /// Degrees the camera goes around for a pixel of the screen.
  static const _perPixel = .3;

  @override
  Widget build(BuildContext context) {
    final moment = Presentation.signalsOf(context).read(space.camera).moment;
    if (moment == null) return const SizedBox.expand();
    final pixel = KnobHandle.of(context).pixel;
    final tool = PathTool(look.view, moment);
    final foot = look.box.bottomCenter - Offset(0, 34 * pixel);
    final tall = look.box.height;
    final tools =
        <(String, IconData, MouseCursor, Sight Function(Sight now, Offset by))>[
          (
            "Look around",
            Icons.visibility_rounded,
            SystemMouseCursors.move,
            (now, by) => now.pannedBy(by.dx / tall, by.dy / tall),
          ),
          (
            "Move",
            Icons.open_with_rounded,
            SystemMouseCursors.move,
            (now, by) => now.movedBy(by.dx / tall, by.dy / tall),
          ),
          (
            "Go around",
            Icons.threesixty_rounded,
            SystemMouseCursors.grab,
            (now, by) => now.orbitedBy(
              -by.dx / pixel * _perPixel,
              -by.dy / pixel * _perPixel,
            ),
          ),
          (
            "Closer",
            Icons.zoom_in_rounded,
            SystemMouseCursors.resizeUpDown,
            (now, by) => now.fartherBy(exp(by.dy / pixel / 200)),
          ),
        ];
    return KnobGrips(
      children: [
        if (isChosen) HandleLines(_way(tool, moment)),
        for (final (at, (name, icon, cursor, change)) in tools.indexed)
          () {
            final place =
                foot + Offset((at - (tools.length - 1) / 2) * 46 * pixel, 0);
            return KnobGrip(
              key: ValueKey(name),
              edit.called(name),
              icon: icon,
              cursor: cursor,
              step: 4 * pixel,
              at: (_) => place,
              move: (edits, to) =>
                  tool.made(edits, (now) => change(now, to - place)),
            );
          }(),
      ],
    );
  }

  /// The way that is still to go, where the picture shows it.
  List<Path> _way(PathTool tool, PathMoment moment) {
    final near = look.sight.distance * .3;
    final end = tool.nearby.end;
    return [
      lineThrough([
        for (var at = moment.seconds; at <= end; at += .1)
          switch (tool.sightAt(at).eye) {
            final eye when eye.distanceTo(look.sight.eye) > near => look.at(
              eye,
            ),
            _ => null,
          },
      ]),
    ];
  }
}
