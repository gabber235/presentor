import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/path_knob.dart";
import "package:presentor_3d/src/studio/path_map.dart";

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
