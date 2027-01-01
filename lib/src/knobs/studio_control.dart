import "dart:async";
import "dart:math";

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/knobs/knob_help.dart";

/// Something the presenter can change in Studio: a [Knob], which brings a
/// fitting control, or a [StudioPanel] of the talk's own over several of
/// them. [Slide.controls] lists those of a slide and [Deck.controls] those of
/// the whole talk.
///
/// One that also has blocks to drag on the timeline is a [TimelineControl].
abstract interface class StudioControl {
  /// What Studio calls it.
  String get label;

  /// The knobs it changes.
  List<Knob<Object>> get knobs;

  /// Builds the control, which changes the knobs through [edit].
  Widget build(BuildContext context, KnobEdit<KnobValues> edit);

  /// The controls that have the handles of this one: itself, or those it is
  /// made of, each in the [KnobSpace] of its own.
  List<StudioControl> get handled;

  /// Builds what is drawn over the slide to change the knobs there, or null
  /// for nothing. It fills the slide, or the [KnobSpace] that names one of
  /// [knobs], and is measured in its units.
  Widget? buildHandle(BuildContext context, KnobEdit<KnobValues> edit);
}

/// A [StudioControl] with blocks on the timeline to drag, such as the moves
/// of a camera. A [StudioPanel] is one where it has a [StudioPanel.track].
abstract interface class TimelineControl implements StudioControl {
  /// What there is to drag on the timeline to change the knobs there, or null
  /// for nothing now. It is worked out from the slide shown, whose signals
  /// [read] gives.
  KnobTrack? trackOf(SignalReader read, KnobEdit<KnobValues> edit);
}

/// From when to when something goes on, in the seconds of a [KnobTrack].
@immutable
class KnobSpan {
  /// Goes on from [start] to [end].
  const KnobSpan(this.start, this.end);

  /// The second at which it begins.
  final double start;

  /// The second at which it has ended.
  final double end;

  @override
  bool operator ==(Object other) =>
      other is KnobSpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => "$start to $end";
}

/// What a control has on the timeline in Studio: a row of blocks, each to
/// drag to another time and to stretch at both ends.
///
/// ```dart
/// StudioPanel(
///   title: "Rain",
///   knobs: [rain],
///   builder: (context, edit) => KnobControl(edit.of(rain)),
///   track: (read, edit) => KnobTrack(
///     clock: seconds,
///     spans: [
///       edit.of(rain).part(
///         (rain) => KnobSpan(rain.from, rain.until),
///         (rain, span) => Rain(span.start, span.end),
///         label: "Rain",
///       ),
///     ],
///   ),
/// )
/// ```
class KnobTrack {
  /// Creates a track with a block for each of [spans].
  const KnobTrack({
    required this.clock,
    required this.spans,
    this.chosen,
    this.looksAt,
  });

  /// The seconds in which the spans are told, such as those of the story. They
  /// can run as they like, also stand still, go back or start again: Studio
  /// puts a block where the talk is while the clock is in it. Where the clock
  /// comes by more than once, that is the time the playhead is in, or else the
  /// nearest one, on the slide that is shown if it is there.
  final Signal<double> clock;

  /// A block each, called as its label says.
  final List<KnobEdit<KnobSpan>> spans;

  /// Which of [spans] the slide shows and changes now, or null. Its block
  /// stands out.
  final int? chosen;

  /// The second at which there is most to see of one of [spans], where a
  /// click on its block goes, or null for its end.
  final double Function(int span)? looksAt;
}

/// A panel of the talk's own in Studio, as a [PresenterPanel] is one in the
/// presenter view: [title] over what [builder] builds, for one control that
/// changes several [knobs] together, such as a sun dial or a scoreboard.
///
/// ```dart
/// final height = Knob.number("sunHeight", 40, min: 0, max: 90, unit: "°");
/// final warmth = Knob.number("sunWarmth", 0.5, min: 0, max: 1);
///
/// final sun = StudioPanel(
///   title: "Sun",
///   knobs: [height, warmth],
///   builder: (context, sun) => Column(
///     children: [
///       KnobControl(sun.of(height)),
///       KnobControl(sun.of(warmth)),
///       KnobButton(
///         "Evening",
///         onPressed: () =>
///             sun.set(sun.value.having(height, 8).having(warmth, 0.9)),
///       ),
///     ],
///   ),
/// );
/// ```
///
/// The builder gets the edit of its knobs. Give the edit of one of them
/// ([EditKnobs.of]), or of a part ([KnobEdit.part]), to a [KnobControl] for
/// its name and its ready control, or to one of the pieces those are made of:
///
/// - [KnobSlider], [KnobNumber], [KnobEntry]: numbers and text.
/// - [KnobSwitch], [KnobChoice], [KnobButton]: choices.
/// - [KnobColor]: a colour, and [KnobRows]: rows.
/// - [KnobGrip]: something to drag, on the slide or in the panel, and
///   [KnobKeys]: the arrow keys for something drawn by the talk.
///
/// A [ConsumerBuilder] in the panel watches the signals of the slide that is
/// shown, as one on the slide does, so a panel can follow the playhead.
///
/// The slide then follows live, a drag is one step to undo, what changed is
/// marked and can go back to the code, and it is saved, without anything
/// else to do. A widget drawn from nothing gets the same by calling
/// [KnobEdit.change] and [KnobEdit.done].
@immutable
class StudioPanel implements TimelineControl {
  /// Creates a panel called [title].
  const StudioPanel({
    required this.title,
    required this.builder,
    this.knobs = const [],
    this.handle,
    this.track,
  });

  /// The words over the panel.
  final String title;

  @override
  final List<Knob<Object>> knobs;

  /// Builds the panel at a fixed width and the height it asks for.
  final Widget Function(BuildContext context, KnobEdit<KnobValues> edit)
  builder;

  /// Builds what is drawn over the slide, such as a [KnobGrip] that changes
  /// several knobs at once, or null for the handles the knobs have
  /// themselves ([KnobKind.handle]). It may give null while there is nothing
  /// to take hold of. [KnobHandle] says how large to draw it.
  final Widget? Function(BuildContext context, KnobEdit<KnobValues> edit)?
  handle;

  /// What there is to drag on the timeline, or null for the track of the first
  /// of the knobs that has one.
  final KnobTrack? Function(SignalReader read, KnobEdit<KnobValues> edit)?
  track;

  @override
  String get label => title;

  @override
  List<StudioControl> get handled => handle == null ? knobs : [this];

  @override
  Widget build(BuildContext context, KnobEdit<KnobValues> edit) =>
      KnobControl(edit, child: builder(context, edit));

  @override
  Widget? buildHandle(BuildContext context, KnobEdit<KnobValues> edit) =>
      handle?.call(context, edit);

  @override
  KnobTrack? trackOf(SignalReader read, KnobEdit<KnobValues> edit) =>
      track == null
      ? knobs
            .whereType<TimelineControl>()
            .map((knob) => knob.trackOf(read, edit))
            .nonNulls
            .firstOrNull
      : track!(read, edit);
}

/// The name of a value with [child], what changes it: with a mark and a way
/// back when it is another than the code gives, and the reason when what is
/// saved is not used.
///
/// ```dart
/// KnobControl(sun.of(height))
/// KnobControl(sun.of(height), child: SunDial(sun.of(height)))
/// KnobControl(
///   edit.part(
///     (sun) => sun.height,
///     (sun, height) => sun.at(height: height),
///     label: "Height",
///     kind: const NumberKind(min: 0, max: 90, unit: "°"),
///   ),
///   beside: true,
/// )
/// ```
class KnobControl<T extends Object> extends StatelessWidget {
  /// Creates the control of [edit]: [child], or else the ready one of
  /// [KnobEdit.kind].
  const KnobControl(
    this.edit, {
    this.child,
    this.beside = false,
    this.help,
    super.key,
  });

  /// The value to change, whose [KnobEdit.label] is the name.
  final KnobEdit<T> edit;

  /// What changes the value, or null for what its kind has ready.
  final Widget? child;

  /// Whether the name stands before the control instead of above it, for a
  /// few small ones under each other. That of a switch always does.
  final bool beside;

  /// A short sentence on what the value does, where its name does not say
  /// enough, or null. It shows over the controls while this one has the focus
  /// or the pointer.
  final String? help;

  Widget _ready(BuildContext context) => switch (edit.kind) {
    final kind? => kind.control(context, edit),
    null => throw StateError(
      '"${edit.label}" has no ready control. Give it a kind or a child',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final control = child ?? _ready(context);
    final problem = _Told.isIn(context) ? null : edit.problem;
    final name = SizedBox(height: 24, child: _Name(edit));
    final plain = switch (control) {
      KnobSwitch() => Row(
        children: [
          Expanded(child: name),
          control,
        ],
      ),
      _ when beside => Row(
        children: [
          SizedBox(width: 84, child: name),
          Expanded(child: control),
        ],
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [name, control],
      ),
    };
    final line = switch (help) {
      final help? => KnobHelp(help, child: plain),
      null => plain,
    };
    if (problem == null) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        _Told(child: line),
        Text(problem, style: 12.0.chrome(color: StudioColors.problem)),
      ],
    );
  }
}

/// The name of a value, with a mark and a way back when it was changed. A
/// screen reader hears it from the control itself.
class _Name extends StatelessWidget {
  const _Name(this.edit);

  final KnobEdit<Object> edit;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: ExcludeSemantics(
          child: Text(
            edit.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 13.0.chrome(weight: 550),
          ),
        ),
      ),
      if (edit.isChanged || edit.problem != null) ...[
        const SizedBox(width: 7),
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            color: StudioColors.accent,
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(
          width: 28,
          height: 24,
          child: IconButton(
            tooltip: edit.back,
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.undo_rounded, size: 15),
            color: StudioColors.accent,
            onPressed: edit.reset,
          ),
        ),
      ],
    ],
  );
}

/// Says that the control around it tells already what is wrong with what was
/// saved.
class _Told extends InheritedWidget {
  const _Told({required super.child});

  static bool isIn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Told>() != null;

  @override
  bool updateShouldNotify(_Told oldWidget) => false;
}

/// Shows what [builder] builds, or in its place what went wrong when it, or
/// a widget in it, throws: a control of a talk never takes the tool around it
/// down. The error is reported as any other.
class ControlGuard extends StatefulWidget {
  /// Guards what [builder] builds for the control called [label].
  const ControlGuard({
    required this.label,
    required this.builder,
    this.onGone,
    this.scale = 1,
    super.key,
  });

  /// What the control is called.
  final String label;

  /// Builds the control, or null for nothing.
  final Widget? Function(BuildContext context) builder;

  /// Called once the control has gone away, such as to end a change it left
  /// open.
  final VoidCallback? onGone;

  /// How much larger to write what went wrong, such as over a slide that is
  /// drawn small.
  final double scale;

  /// Has a widget that throws under a [ControlGuard] show there what went
  /// wrong, and gives back what puts the [ErrorWidget.builder] of before in
  /// place again. The tool that shows controls calls it once for as long as
  /// it is up.
  static VoidCallback install() {
    final before = ErrorWidget.builder;
    Widget guarded(FlutterErrorDetails details) =>
        _FailedPart(details, otherwise: before);
    ErrorWidget.builder = guarded;
    return () {
      if (ErrorWidget.builder == guarded) ErrorWidget.builder = before;
    };
  }

  @override
  State<ControlGuard> createState() => _ControlGuardState();
}

class _ControlGuardState extends State<ControlGuard> {
  @override
  void dispose() {
    if (widget.onGone case final gone?) scheduleMicrotask(gone);
    super.dispose();
  }

  Widget _guarded(BuildContext context) {
    try {
      return widget.builder(context) ?? const SizedBox.shrink();
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: "presentor",
          context: ErrorDescription(
            'while building the control "${widget.label}"',
          ),
        ),
      );
      return _Failed(error);
    }
  }

  @override
  Widget build(BuildContext context) => _GuardScope(
    label: widget.label,
    scale: widget.scale,
    child: _SizedAnyway(child: Builder(builder: _guarded)),
  );
}

class _GuardScope extends InheritedWidget {
  const _GuardScope({
    required this.label,
    required this.scale,
    required super.child,
  });

  final String label;
  final double scale;

  @override
  bool updateShouldNotify(_GuardScope oldWidget) =>
      scale != oldWidget.scale || label != oldWidget.label;
}

/// Stands where a widget threw: says so in a guarded control, and shows what
/// the app would show anywhere else.
class _FailedPart extends StatelessWidget {
  const _FailedPart(this.details, {required this.otherwise});

  final FlutterErrorDetails details;
  final ErrorWidgetBuilder otherwise;

  @override
  Widget build(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_GuardScope>() == null
      ? otherwise(details)
      : _Failed(details.exception);
}

class _Failed extends StatelessWidget {
  const _Failed(this.error);

  final Object error;

  String get _reason => switch (error) {
    StateError(:final message) => message,
    FormatException(:final message) => message,
    _ => "$error".split("\n").first,
  };

  @override
  Widget build(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_GuardScope>();
    if (scope == null) return const SizedBox.shrink();
    return Transform.scale(
      scale: scope.scale,
      alignment: Alignment.topLeft,
      child: Align(
        alignment: Alignment.topLeft,
        heightFactor: 1,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xF0322B28),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            "Can't show ${scope.label}. $_reason",
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: 12.0.chrome(color: StudioColors.problem),
          ),
        ),
      ),
    );
  }
}

/// Keeps a size when the layout of its child failed, so what is around it
/// is still laid out.
class _SizedAnyway extends SingleChildRenderObjectWidget {
  const _SizedAnyway({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSizedAnyway();
}

class _RenderSizedAnyway extends RenderProxyBox {
  @override
  void performLayout() {
    final child = this.child;
    child?.layout(constraints, parentUsesSize: true);
    size = child != null && child.hasSize
        ? child.size
        : constraints.constrain(Size(min(constraints.maxWidth, 200), 24));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child?.hasSize ?? false) super.paint(context, offset);
  }

  /// Leaves it to the child what is hit, as a handle can lie outside the
  /// space it is measured in.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      (child?.hasSize ?? false) &&
      super.hitTestChildren(result, position: position);
}
