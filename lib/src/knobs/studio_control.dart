import "dart:math";

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Something the presenter can change in Studio: a [Knob], which brings a
/// fitting control, or a [StudioPanel] of the talk's own over several of
/// them. [Slide.controls] lists those of a slide and [Deck.controls] those of
/// the whole talk.
abstract interface class StudioControl {
  /// What Studio calls it.
  String get label;

  /// The knobs it changes.
  List<Knob<Object>> get knobs;

  /// Builds the control, which changes the knobs through [edit].
  Widget build(BuildContext context, KnobEdit<KnobValues> edit);

  /// Builds what is drawn over the slide to change the knobs there, or null
  /// for nothing.
  Widget? buildHandle(BuildContext context, KnobEdit<KnobValues> edit);
}

/// A panel of the talk's own in Studio, as a [PresenterPanel] is one in the
/// presenter view: [title] over what [builder] builds, for one control that
/// changes several [knobs] together, such as a sun dial or a scoreboard.
///
/// The builder gets the edit of its knobs. Give it, or the edit of one knob
/// ([EditKnobs.of]) or of a part ([KnobEdit.part]), to the pieces Studio's
/// own controls are made of:
///
/// - [KnobControl]: a knob with its name and its ready control.
/// - [KnobSlider], [KnobNumber], [KnobEntry], [KnobMeasures]: numbers and
///   text.
/// - [KnobSwitch], [KnobChoice], [KnobButton]: choices.
/// - [KnobColor]: a colour, and [KnobRows]: rows.
/// - [KnobGrip]: something to drag, on the slide or in the panel, and
///   [KnobKeys]: the arrow keys for something drawn by the talk.
///
/// The slide then follows live, a drag is one step to undo, what changed is
/// marked and can go back to the code, and it is saved, without anything
/// else to do. A widget drawn from nothing gets the same by calling
/// [KnobEdit.change] and [KnobEdit.done].
///
/// ```dart
/// StudioPanel(
///   title: "Sun",
///   knobs: [_height, _warmth],
///   builder: (context, sun) => Column(children: [
///     KnobControl(sun, _height),
///     KnobControl(sun, _warmth),
///     KnobButton("Evening", onPressed: () => sun.set(
///       sun.value.having(_height, 8).having(_warmth, 0.9),
///     )),
///   ]),
/// )
/// ```
@immutable
class StudioPanel implements StudioControl {
  /// Creates a panel called [title].
  const StudioPanel({
    required this.title,
    required this.builder,
    this.knobs = const [],
    this.handle,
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
  /// to take hold of.
  final Widget? Function(BuildContext context, KnobEdit<KnobValues> edit)?
  handle;

  @override
  String get label => title;

  @override
  Widget build(BuildContext context, KnobEdit<KnobValues> edit) =>
      KnobLine(edit, child: builder(context, edit));

  @override
  Widget? buildHandle(BuildContext context, KnobEdit<KnobValues> edit) {
    if (handle case final handle?) return handle(context, edit);
    final own = [for (final knob in knobs) ?knob.buildHandle(context, edit)];
    if (own.isEmpty) return null;
    return Stack(fit: StackFit.expand, children: own);
  }
}

/// A knob with its name and its ready control, as Studio shows it, for in a
/// [StudioPanel]: [edit] is the one the panel gets.
class KnobControl extends StatelessWidget {
  /// Creates the control of [knob].
  const KnobControl(this.edit, this.knob, {super.key});

  /// The edit of the knobs of the panel.
  final KnobEdit<KnobValues> edit;

  /// The knob to change.
  final Knob<Object> knob;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: knob.build(context, edit),
  );
}

/// The name of a value over [child], its control, with a mark and a way back
/// when it is another than the code gives, and the reason when what is saved
/// is not taken.
class KnobLine extends StatelessWidget {
  /// Creates the line of [edit].
  const KnobLine(this.edit, {required this.child, super.key});

  /// The value.
  final KnobEdit<Object> edit;

  /// What changes it.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final problem = edit.problem;
    final changed = edit.isChanged || problem != null;
    final inline = child is KnobSwitch;
    final name = Row(
      children: [
        Flexible(
          child: Text(
            edit.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 13.0.chrome(weight: 550),
          ),
        ),
        if (changed) ...[
          const SizedBox(width: 7),
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: KnobLook.accent,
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
              color: KnobLook.accent,
              onPressed: edit.reset,
            ),
          ),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 24,
          child: inline
              ? Row(
                  children: [
                    Expanded(child: name),
                    child,
                  ],
                )
              : name,
        ),
        if (!inline) ...[const SizedBox(height: 4), child],
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              "What was saved is not used. $problem",
              style: 12.0.chrome(color: KnobLook.problem),
            ),
          ),
      ],
    );
  }
}

/// A control for a part of a value with several of them, with its name
/// before it. Put one under the other in the [KnobKind.control] of a kind of
/// your own.
///
/// ```dart
/// KnobPart(
///   edit.part((sun) => sun.height, (sun, height) => sun.at(height: height)),
///   label: "Height",
///   kind: const NumberKind(min: 0, max: 90, unit: "°"),
/// )
/// ```
class KnobPart<P extends Object> extends StatelessWidget {
  /// Creates the control of [kind] for [edit].
  const KnobPart(
    this.edit, {
    required this.label,
    required this.kind,
    super.key,
  });

  /// The part to change.
  final KnobEdit<P> edit;

  /// The name before the control.
  final String label;

  /// What the part is.
  final KnobKind<P> kind;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ),
        Expanded(child: kind.control(edit)),
      ],
    ),
  );
}

/// Shows what [builder] builds, or in its place what went wrong when it, or
/// a widget in it, throws: a control of a talk never takes the tool around it
/// down. The error is reported as any other.
class ControlGuard extends StatefulWidget {
  /// Guards what [builder] builds for the control called [label].
  const ControlGuard({
    required this.label,
    required this.builder,
    this.small = false,
    super.key,
  });

  /// What the control is called.
  final String label;

  /// Builds the control, or null for nothing.
  final Widget? Function(BuildContext context) builder;

  /// Whether to show nothing in the place of a control that failed, such as
  /// for a handle on the slide, whose control says it already.
  final bool small;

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
    small: widget.small,
    child: _SizedAnyway(child: Builder(builder: _guarded)),
  );
}

class _GuardScope extends InheritedWidget {
  const _GuardScope({
    required this.label,
    required this.small,
    required super.child,
  });

  final String label;
  final bool small;

  @override
  bool updateShouldNotify(_GuardScope oldWidget) =>
      small != oldWidget.small || label != oldWidget.label;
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
    if (scope == null || scope.small) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0x1FFFBF78),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        "${scope.label} does not work: $_reason",
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
        style: 12.0.chrome(color: KnobLook.problem),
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
