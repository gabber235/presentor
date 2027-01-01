import "package:flutter/foundation.dart" show internal;
import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A side of an element, which [TransitionProperties.slideIn] comes from and
/// [TransitionProperties.slideOut] goes to.
enum Edge {
  /// The side above the element.
  top,

  /// The side below the element.
  bottom,

  /// The side left of the element.
  left,

  /// The side right of the element.
  right;

  /// The offset [distance] away from the element on this side.
  Offset offset(double distance) => switch (this) {
    Edge.top => Offset(0, -distance),
    Edge.bottom => Offset(0, distance),
    Edge.left => Offset(-distance, 0),
    Edge.right => Offset(distance, 0),
  };
}

/// The signals that make an element appear, move and leave: its opacity, transform, way in and wash.
/// | Wrap the element in a [Transition] to show it, and animate it with helpers such as [popIn], [enter] and [fadeOut].
class TransitionProperties {
  /// Creates the signals of a visible element, from [opacity] and [transform] when given.
  factory TransitionProperties({
    Signal<double>? opacity,
    Matrix4Signal? transform,
    String? debugLabel,
  }) {
    return TransitionProperties._(
      opacity:
          opacity?.fillinDebugLabel(childDebugLabel(debugLabel, "opacity")) ??
          Signal(
            defaultOpacity,
            debugLabel: childDebugLabel(debugLabel, "opacity"),
          ),
      transform:
          transform?.fillinDebugLabel(
            childDebugLabel(debugLabel, "transform"),
          ) ??
          Matrix4Signal(debugLabel: childDebugLabel(debugLabel, "transform")),
      arrival: _arrival(debugLabel),
      wash: _wash(debugLabel),
    );
  }

  /// Creates the signals of an element that starts invisible.
  factory TransitionProperties.hidden({String? debugLabel}) {
    return TransitionProperties._(
      opacity: Signal.constant(
        0,
        debugLabel: childDebugLabel(debugLabel, "opacity"),
      ),
      transform: Matrix4Signal(
        debugLabel: childDebugLabel(debugLabel, "transform"),
      ),
      arrival: _arrival(debugLabel),
      wash: _wash(debugLabel),
    );
  }

  const TransitionProperties._({
    required this.opacity,
    required this.transform,
    required this.arrival,
    required this.wash,
  });

  static Signal<Arrival> _arrival(String? debugLabel) => Signal.constant(
    Arrival.rest,
    debugLabel: childDebugLabel(debugLabel, "arrival"),
  );

  static Signal<double> _wash(String? debugLabel) =>
      Signal.constant(0.0, debugLabel: childDebugLabel(debugLabel, "wash"));

  /// Creates [count] visible transitions labelled `"${label}_$index"`.
  static List<TransitionProperties> list(int count, {String? label}) =>
      labeledList(
        count,
        (_, label) => TransitionProperties(debugLabel: label),
        label: label,
      );

  /// Creates [count] hidden transitions labelled `"${label}_$index"`.
  ///
  /// ```dart
  /// final cards = TransitionProperties.hiddenList(5, label: "card");
  /// ```
  static List<TransitionProperties> hiddenList(int count, {String? label}) =>
      labeledList(
        count,
        (_, label) => TransitionProperties.hidden(debugLabel: label),
        label: label,
      );

  /// Returns these properties with debug labels derived from [label].
  ///
  /// The relabeled signals keep their identity, so the result animates the
  /// same state. Returns these properties unchanged when [label] is `null`.
  TransitionProperties overrideDebugLabel(String? label) {
    if (label == null) return this;
    return TransitionProperties._(
      opacity: opacity.fillinDebugLabel("${label}_opacity", force: true),
      transform: transform.fillinDebugLabel("${label}_transform", force: true),
      arrival: arrival.fillinDebugLabel("${label}_arrival", force: true),
      wash: wash.fillinDebugLabel("${label}_wash", force: true),
    );
  }

  /// How visible the element is, from 0 to 1.
  final Signal<double> opacity;

  /// The transform of the element, such as a move or scale.
  final Matrix4Signal transform;

  /// Where the element is on its way in ([enter], [popIn]), drawn on top of
  /// [transform] for the size the element has in each frame.
  final Signal<Arrival> arrival;

  /// How far the element is covered with the colour of the page, from 0
  /// (not at all) to 1 (it looks gone). The element is drawn whole under
  /// the wash, so it still covers what lies behind it: this is how a
  /// [SpotlightExtension.spotlight] dims, where [opacity] would let what
  /// lies behind show through.
  final Signal<double> wash;

  /// The signals that make up these properties, for example to pass to
  /// [AnimationRef.reset].
  List<Signal> get signals => [opacity, transform, arrival, wash];

  /// Whether the element is visible right now.
  bool isVisible(AnimationRef ref) {
    return ref.signals.read(opacity) > 0;
  }

  /// Makes the element invisible at once, leaving its transform as it is.
  Script hide() => opacity.set(0.0);

  /// Makes the element fully visible at once, leaving its transform as it is.
  Script show() => opacity.set(1.0);

  /// Brings the element forward for a spotlight: in the last 80% of [time] it
  /// shows in full, loses its wash and grows to [scale].
  @internal
  Script comeForward(Duration time, [double scale = 1.1]) {
    final duration = time * 0.8;
    return [
      opacity(1.0, duration),
      wash(0.0, duration),
      transform.scale(scale, duration, curve: Entrance.bump),
    ].all().delayed(time - duration);
  }

  /// Dims the element for a spotlight on others: in the first 70% of [time] it
  /// is washed to [dimmedWash] and shrinks to [scale].
  @internal
  Script stepBack(Duration time, [double scale = 0.9]) {
    final duration = time * 0.7;
    return [
      wash(dimmedWash, duration),
      transform.scale(scale, duration, curve: Curves.fastEaseInToSlowEaseOut),
    ].all();
  }

  /// Brings the element back from a spotlight, to how it looks without one.
  @internal
  Script backToRest(Duration time) => [
    opacity(1.0, time),
    wash(0.0, time),
    transform.scale(1.0, time, curve: Curves.fastEaseInToSlowEaseOut),
  ].all();

  /// Fades in while sliding into place from [from], [distance] away, or
  /// from [offset] when given.
  ///
  /// ```dart
  /// card.slideIn(600.ms, from: Edge.top, distance: 40);
  /// ```
  Script slideIn(
    Duration duration, {
    Edge? from,
    double distance = 16.0,
    Offset? offset,
    double fromOpacity = 0.0,
    double toOpacity = 1.0,
    Curve curve = Curves.easeInOutCubic,
  }) {
    assert(from == null || offset == null, "Pass either from or offset");
    final start = offset ?? from?.offset(distance) ?? Offset.zero;
    return [
      opacity(toOpacity, duration, from: fromOpacity, curve: curve),
      transform.translate(
        duration,
        x: 0.0,
        y: 0.0,
        fromX: start.dx,
        fromY: start.dy,
        curve: curve,
      ),
    ].all();
  }

  /// Fades out while sliding away towards [to], [distance] away, or to
  /// [offset] when given.
  ///
  /// ```dart
  /// card.slideOut(400.ms, to: Edge.left);
  /// ```
  Script slideOut(
    Duration duration, {
    Edge? to,
    double distance = 16.0,
    Offset? offset,
    double fromOpacity = 1.0,
    double toOpacity = 0.0,
    Curve curve = Curves.easeInOutCubic,
  }) {
    assert(to == null || offset == null, "Pass either to or offset");
    final end = offset ?? to?.offset(distance) ?? Offset.zero;
    return [
      opacity(toOpacity, duration, from: fromOpacity, curve: curve),
      transform.translate(
        duration,
        x: end.dx,
        y: end.dy,
        fromX: 0.0,
        fromY: 0.0,
        curve: curve,
      ),
    ].all();
  }

  /// Plays [entrance] for this element alone.
  ///
  /// ```dart
  /// yield heading.enter(Entrance.block);
  /// ```
  EntranceScript enter(Entrance entrance) => [this].enter(entrance);

  /// Grows the element in where it stands over [duration], as
  /// [Entrance.pop] does: a small element starts small and swings a little
  /// past its size, a large one starts barely smaller and settles calmly.
  ///
  /// The element ends at [toScale] and [toOpacity].
  EntranceScript popIn(
    Duration duration, {
    double toScale = 1.0,
    double toOpacity = 1.0,
  }) => EntranceScript(
    entrance: Entrance.pop.over(duration),
    transitions: [this],
    slots: const [0],
    toScale: toScale,
    toOpacity: toOpacity,
  );

  /// Shrinks the element to [toScale] while it fades to [toOpacity], over [duration].
  Script popOut(
    Duration duration, {
    double? fromScale,
    double toScale = 0.8,
    double? fromOpacity,
    double toOpacity = 0.0,
    Curve curve = Curves.easeOut,
  }) {
    return [
      opacity(toOpacity, duration, from: fromOpacity, curve: curve),
      transform.scale(toScale, duration, from: fromScale, curve: curve),
    ].all();
  }

  /// Fades the element in to [toOpacity] over [duration].
  Script fadeIn(
    Duration duration, {
    double? fromOpacity,
    double toOpacity = 1.0,
    Curve curve = Curves.easeOut,
  }) {
    return [
      opacity(toOpacity, duration, from: fromOpacity, curve: curve),
    ].all();
  }

  /// Fades the element out to [toOpacity] over [duration].
  Script fadeOut(
    Duration duration, {
    double? fromOpacity,
    double toOpacity = 0.0,
    Curve curve = Curves.easeOut,
  }) {
    return [
      opacity(toOpacity, duration, from: fromOpacity, curve: curve),
    ].all();
  }
}

/// Shows [child] as its [properties] say: their opacity, transform, way in and wash.
class Transition extends ConsumerWidget {
  /// Creates a transition of [child] driven by [properties].
  const Transition({required this.properties, required this.child, super.key});

  /// The signals that drive the transition.
  final TransitionProperties properties;

  /// What appears, moves and leaves.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SignaledOpacity(
      signal: properties.opacity,
      child: SignaledTransform(
        signal: properties.transform,
        child: Arrived(
          arrival: ref.watch(properties.arrival),
          child: Washed(wash: ref.watch(properties.wash), child: child),
        ),
      ),
    );
  }
}

/// Draws [child] whole and covers its box with the colour of the page
/// ([ColorScheme.surface]) [wash] of the way, from 0 (not at all) to 1
/// (only the page shows). See [TransitionProperties.wash].
class Washed extends SingleChildRenderObjectWidget {
  /// Creates a wash of [child] [wash] of the way.
  const Washed({required this.wash, super.child, super.key});

  /// How far the child is covered with the colour of the page, from 0 to 1.
  final double wash;

  @override
  RenderWashed createRenderObject(BuildContext context) =>
      RenderWashed(wash: wash, color: Theme.of(context).colorScheme.surface);

  @override
  void updateRenderObject(BuildContext context, RenderWashed renderObject) {
    renderObject
      ..wash = wash
      ..color = Theme.of(context).colorScheme.surface;
  }
}

/// See [Washed].
class RenderWashed extends RenderProxyBox {
  /// Creates the render object with [wash] in [color].
  RenderWashed({required double wash, required Color color})
    : _wash = wash,
      _color = color;

  /// How far the child is covered, from 0 to 1.
  double get wash => _wash;
  double _wash;

  /// Changes the wash and repaints.
  set wash(double value) {
    if (value == _wash) return;
    _wash = value;
    markNeedsPaint();
  }

  /// The colour of the wash, the colour of the page.
  Color get color => _color;
  Color _color;

  /// Changes the colour and repaints.
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    paintWash(context.canvas, offset & size, color, wash);
  }
}

/// Covers [box] on [canvas] with [color] [wash] of the way, the wash of
/// [TransitionProperties.wash]; nothing when [wash] is 0.
void paintWash(Canvas canvas, Rect box, Color color, double wash) {
  if (wash <= 0) return;
  canvas.drawRect(
    box,
    Paint()..color = color.withValues(alpha: color.a * wash.clamp(0.0, 1.0)),
  );
}

/// Draws [child] where [arrival] puts it on its way in, for the size the
/// child has in this frame ([Arrival.transformFor]).
///
/// Layout is untouched: the child keeps its place and size, and only its
/// picture (and where it is hit) moves.
class Arrived extends SingleChildRenderObjectWidget {
  /// Creates a picture of [child] moved as [arrival] says.
  const Arrived({required this.arrival, super.child, super.key});

  /// Where the child is on its way in.
  final Arrival arrival;

  @override
  RenderArrived createRenderObject(BuildContext context) =>
      RenderArrived(arrival);

  @override
  void updateRenderObject(BuildContext context, RenderArrived renderObject) {
    renderObject.arrival = arrival;
  }
}

/// See [Arrived].
class RenderArrived extends RenderProxyBox {
  /// Creates the render object at [arrival].
  RenderArrived(this._arrival);

  Arrival _arrival;

  /// Where the child is on its way in.
  Arrival get arrival => _arrival;

  /// Changes the arrival and repaints.
  set arrival(Arrival value) {
    if (value == _arrival) return;
    _arrival = value;
    markNeedsPaint();
  }

  Matrix4 get _transform => _arrival.transformFor(size);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );
}
