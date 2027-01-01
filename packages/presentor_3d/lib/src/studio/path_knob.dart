import "dart:convert";
import "dart:math";

import "package:flutter/foundation.dart" show listEquals;
import "package:material_ui/material_ui.dart" hide Matrix4;
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/number_words.dart";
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
            label: path.nameOf(path.legs[leg].id!),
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
  PathEdits load(Object saved) =>
      PathEdits.fromJson(saved, nameOf: path.nameOf);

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
  String show(PathEdits value) => switch (partsOf(value)) {
    null => "Talk default",
    final said => [
      for (final (:name, :words) in said.parts) "$name: $words",
    ].join("; "),
  };

  /// What was changed of each shot, in the order of the path, and then of those
  /// the path has no longer.
  @override
  SaidParts? partsOf(PathEdits value) {
    if (value.byId.isEmpty) return null;
    final moves = value.byId.values.any(
      (it) => it.aside != 0 || it.up != 0 || it.back != 0,
    );
    return (
      parts: [
        for (final id in [...path.ids.nonNulls, ...path.lostIn(value)])
          if (value.byId[id] case final edit?)
            (name: path.nameOf(id), words: edit.words),
      ],
      note: moves
          ? "1 × is the original distance from the camera to the point it "
                "looks at."
          : null,
    );
  }

  @override
  Widget control(BuildContext context, KnobEdit<PathEdits> edit) =>
      ConsumerBuilder(
        builder: (context, ref) {
          final moment = ref.watch(space.camera).moment;
          if (moment == null) return const SizedBox.shrink();
          return PathControl(space, edit, moment);
        },
      );
}

/// What Studio calls the shots of a path.
extension PathNames on ShotPath {
  /// What the shot with [id] is called in Studio, so that no two shots read the
  /// same: with the id where another shot is called the same or the name has
  /// signs that stand for something on a card, and only the id where the code
  /// has no such shot any more.
  String nameOf(String id) {
    final at = ids.indexOf(id);
    if (at < 0) return "${id._asWord} (missing shot)";
    final name = names[at];
    final isAlone = names.where((it) => it == name).length == 1;
    final line = name.replaceAllMapped(
      RegExp(r"[\\\n\r]"),
      (sign) => switch (sign[0]) {
        "\n" => r"\n",
        "\r" => r"\r",
        _ => r"\\",
      },
    );
    return isAlone && !name.contains(RegExp('[(":;]'))
        ? line
        : "$line (${id._asWord})";
  }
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
    if (start != 0)
      "Starts ${start.abs().inFull} s ${start > 0 ? "later" : "earlier"}",
    if (length != 0)
      "Lasts ${length.abs().inFull} s ${length > 0 ? "longer" : "less"}",
    for (final (by, more, less) in [
      (aside, "Right", "Left"),
      (up, "Up", "Down"),
      (back, "Back", "Forward"),
    ])
      if (by != 0) "${by > 0 ? more : less} ${by.abs().inFull} ×",
    for (final (label, by) in [("Turn", -turn), ("Tilt", tilt), ("Lean", lean)])
      if (by != 0) "$label ${by > 0 ? "+" : ""}${by.inFull}°",
    if (far != 1) "Distance ${far.inFull} ×",
    if (lens != 0)
      "Lens ${lens.abs().inFull}° ${lens > 0 ? "wider" : "narrower"}",
    for (final MapEntry(:key, :value) in unread.entries)
      "${key._asWord} ${jsonEncode(value)}",
    if (this == const LegEdit()) "no change",
  ].join(", ");
}

/// Changes the shot of now, below a map of the way of the camera, once the
/// slide shows the space, which it may do only some frames after its settings
/// are there.
class PathControl extends StatefulWidget {
  /// Creates the control of [edit] for the camera of [space] at [moment].
  const PathControl(this.space, this.edit, this.moment, {super.key});

  /// The space.
  final Space space;

  /// The changes.
  final KnobEdit<PathEdits> edit;

  /// Where on the path the camera is.
  final PathMoment moment;

  @override
  State<PathControl> createState() => _PathControlState();
}

class _PathControlState extends State<PathControl> {
  static const _seconds = NumberKind(step: .05, unit: " s");
  static const _turn = NumberKind(min: -90, max: 90, step: .5, unit: "°");
  static const _lean = NumberKind(min: -30, max: 30, step: .5, unit: "°");
  static const _far = NumberKind(min: .2, max: 3, step: .01, unit: " ×");
  static const _lens = NumberKind(min: 4, max: 120, step: .5, unit: "°");
  static const _patience = 3;

  int _waited = 0;

  /// Held here and not at its field, since a move that goes past this moment
  /// brings the settings of another shot.
  _AskedTime? _asked;

  @override
  void didUpdateWidget(PathControl old) {
    super.didUpdateWidget(old);
    if (old.moment.seconds != widget.moment.seconds) _asked = null;
  }

  Widget _waiting() {
    if (_waited++ < _patience) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final PathControl(:space, :edit, :moment) = widget;
    final view = RenderSpace.showing(space, Presentation.signalsOf(context));
    if (view == null || !view.hasSize) return _waiting();
    _waited = 0;
    final at = moment.nearest;
    final code = moment.path.code;
    KnobEdit<LegEdit> of(String id, String label) => edit.part(
      (edits) => edits.of(id),
      (edits, of) => edits.having(id, of),
      label: label,
    );
    final id = code.ids[at]!;
    final name = code.nameOf(id);
    final shot = of(id, name);
    Widget line(
      String label,
      String help,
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
      help: help,
    );
    final asked = _asked;
    final note = asked?.noteIn(code, edit.value);
    Widget time(
      String label,
      String help,
      double Function(KnobSpan span) read,
      KnobSpan Function(KnobSpan span, double value) write, {
      required String Function(String time) moved,
    }) {
      final time = edit
          .called(name)
          .part(
            (edits) => read(code.edited(edits).spanOf(at - 1)),
            (edits, value) => code.timed(
              edits,
              at - 1,
              write(code.edited(edits).spanOf(at - 1), value),
            ),
            label: label,
            kind: _seconds,
          );
      return Column(
        key: ValueKey((id, label)),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          KnobControl(
            KnobEdit(
              label: time.label,
              spoken: time.spoken,
              kind: time.kind,
              unread: time.unread,
              back: time.back,
              value: () => time.value,
              original: () => time.original,
              onStart: time.start,
              onChange: (value) {
                _asked = _AskedTime(id, label, value, read, moved);
                time.change(value);
              },
              onDone: () {
                time.done();
                if (mounted) setState(() => _asked?.got = time.value);
              },
              onCancel: () {
                _asked = null;
                time.cancel();
              },
            ),
            beside: true,
            help: help,
          ),
          if (note != null && asked!.id == id && asked.label == label)
            _Note(note),
        ],
      );
    }

    final lens = view.sightOf(code.shots[at]).lens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        PathMap(view, edit, moment),
        if (note != null && asked!.id != id)
          _Note("${code.nameOf(asked.id)}: $note"),
        KnobControl(
          shot,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              if (at > 0) ...[
                time(
                  "Starts at",
                  "When the move begins on this camera path.",
                  (span) => span.start,
                  (span, to) => KnobSpan(to, to + span.end - span.start),
                  moved: (time) =>
                      "Starts at $time to keep the moves in order.",
                ),
                time(
                  "Lasts",
                  "How long the move takes.",
                  (span) => span.end - span.start,
                  (span, to) => KnobSpan(span.start, span.start + to),
                  moved: (_) => "A move must last at least 0.2 s.",
                ),
              ],
              line(
                "Turn",
                "Look left or right.",
                (it) => -it.turn,
                (to) => {"turn": -to},
                _turn,
              ),
              line(
                "Tilt",
                "Look up or down.",
                (it) => it.tilt,
                (to) => {"tilt": to},
                _turn,
              ),
              line(
                "Lean",
                "Tip the picture to one side.",
                (it) => it.lean,
                (to) => {"lean": to},
                _lean,
              ),
              line(
                "Distance",
                "How far ahead the camera looks. 1 × is the original distance.",
                (it) => it.far,
                (to) => {"far": to},
                _far,
              ),
              line(
                "Lens",
                "A larger angle shows a wider view.",
                (it) => lens + it.lens,
                (to) => {"lens": to - lens},
                _lens,
              ),
            ],
          ),
        ),
        for (final lost in code.lostIn(edit.value))
          if (of(lost, code.nameOf(lost)) case final missing)
            KnobControl(
              missing,
              child: Text(
                [
                  "This shot is missing from the camera path. Your edits are "
                      "saved but have no effect.",
                  if (missing.isChanged) "Use the reset arrow to remove them.",
                ].join(" "),
                style: 12.0.chrome(color: StudioColors.problem),
              ),
            ),
      ],
    );
  }
}

/// A time that was asked for the move to a shot, and what it became.
class _AskedTime {
  _AskedTime(this.id, this.label, this.asked, this.read, this.moved);

  /// What the times of a path are rounded to ([PathTimes.timed]).
  static const _fine = .01;

  /// The id of the shot.
  final String id;

  /// The setting it was asked with.
  final String label;

  /// What was asked for.
  final double asked;

  /// The time in when the move begins and ends.
  final double Function(KnobSpan span) read;

  /// Why it became another time and not [asked].
  final String Function(String time) moved;

  /// What it became, once that was kept.
  double? got;

  /// What to say of it as long as [path] with [edits] has it so, or null when
  /// it is as it was asked for.
  String? noteIn(ShotPath path, PathEdits edits) {
    final got = this.got;
    final at = path.ids.indexOf(id);
    if (got == null || at < 1 || (asked - got).abs() <= _fine) return null;
    if (read(path.edited(edits).spanOf(at - 1)) != got) return null;
    return moved(_PathControlState._seconds.show(got));
  }
}

/// Why something is not as it was asked for, which comes into view by itself.
class _Note extends StatefulWidget {
  _Note(this.text) : super(key: ValueKey(text));

  final String text;

  @override
  State<_Note> createState() => _NoteState();
}

class _NoteState extends State<_Note> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.findRenderObject()!.showOnScreen(duration: 180.ms);
    });
  }

  @override
  Widget build(BuildContext context) =>
      Text(widget.text, style: 12.0.chrome(color: ChromeColors.muted));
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
            "Move camera",
            Icons.open_with_rounded,
            SystemMouseCursors.move,
            (now, by) => now.movedBy(by.dx / tall, by.dy / tall),
          ),
          (
            "Move around subject",
            Icons.threesixty_rounded,
            SystemMouseCursors.grab,
            (now, by) => now.orbitedBy(
              -by.dx / pixel * _perPixel,
              -by.dy / pixel * _perPixel,
            ),
          ),
          (
            "Closer or farther",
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
              edit,
              action: name,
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
