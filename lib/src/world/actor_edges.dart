import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Draws one line from [from] to [to], both in the coordinates of the box
/// of the [ActorEdges] that draws it.
typedef EdgePainter = void Function(Canvas canvas, Offset from, Offset to);

/// A line from one actor to another, drawn by [ActorEdges].
@immutable
class ActorEdge {
  /// Creates a line from [from] to [to].
  const ActorEdge(
    this.from,
    this.to, {
    this.progress,
    this.opacity = 1.0,
    this.paint,
  });

  /// The actor the line starts at.
  final Actor from;

  /// The actor the line ends at.
  final Actor to;

  /// How much of the line is drawn, from its tail to its head, or null to
  /// draw all of it.
  final EdgeProperties? progress;

  /// How much there is of the line, from 0 (nothing) to 1 (drawn in full),
  /// such as an edge of a graph that fades while the graph is rewired.
  /// Lines that follow each other with the same opacity below 1 fade as one
  /// picture, so where they meet is not drawn twice as dark.
  final double opacity;

  /// How this line is drawn, or null for the painter of its [ActorEdges].
  final EdgePainter? paint;
}

/// Lines between actors of the world it is in, drawn from where the world
/// stands them in each frame.
///
/// Give it as the view of a [LayerActor] that stands in the same parent as
/// the actors it joins, so it fills their parent's box and is drawn under
/// them by its [Actor.order]:
///
/// ```dart
/// final cables = LayerActor(
///   "cables",
///   parent: network,
///   order: -1,
///   (context) => ActorEdges(edges: [ActorEdge(router, lanSwitch)]),
/// );
/// ```
///
/// Guarantees:
///
/// * A line runs between the boxes the world laid its actors out at in the
///   frame being painted, so it follows an actor that moves, also on its
///   way between two places, without a frame behind. An actor's transition
///   (a pop, a scale) does not move its end.
/// * A line to an actor that is not drawn is left out.
class ActorEdges extends ConsumerWidget {
  /// Creates the lines of [edges].
  const ActorEdges({
    required this.edges,
    this.color,
    this.width = 4.0,
    this.paintEdge,
    this.endsAtEdges = false,
    super.key,
  });

  /// The lines to draw.
  final List<ActorEdge> edges;

  /// The colour of a plain line, by default the theme's primary colour.
  final Color? color;

  /// The width of a plain line.
  final double width;

  /// How a line is drawn when its [ActorEdge.paint] is null.
  final EdgePainter? paintEdge;

  /// Whether a line ends where it meets the boxes of its actors, instead of
  /// at their middles.
  final bool endsAtEdges;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = this.color ?? Theme.of(context).colorScheme.primary;
    final plain = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final segments = <_Segment>[
      for (final edge in edges)
        if (edge.opacity > 0)
          if (_drawn(ref, edge) case (final tail, final head)?)
            (edge.from, edge.to, tail, head, edge.opacity, edge.paint),
    ];
    final fallback =
        paintEdge ?? (canvas, from, to) => canvas.drawLine(from, to, plain);
    return ActorsPaint(
      (canvas, size, rectOf) =>
          _paintLines(canvas, rectOf, segments, fallback, endsAtEdges),
    );
  }

  static (double, double)? _drawn(WidgetRef ref, ActorEdge edge) =>
      switch (edge.progress) {
        null => (0.0, 1.0),
        final progress => progress.watchDrawn(ref),
      };
}

typedef _Segment = (
  Actor from,
  Actor to,
  double tail,
  double head,
  double opacity,
  EdgePainter? paint,
);

/// Paints [segments] between the boxes [rectOf] gives, each with its own
/// painter or [fallback], ending them at the boxes' edges when
/// [endsAtEdges].
void _paintLines(
  Canvas canvas,
  Rect? Function(Actor actor) rectOf,
  List<_Segment> segments,
  EdgePainter fallback,
  bool endsAtEdges,
) {
  final lines = <(Offset, Offset, double, EdgePainter)>[];
  for (final (fromActor, toActor, tail, head, opacity, paint) in segments) {
    final fromBox = rectOf(fromActor);
    final toBox = rectOf(toActor);
    if (fromBox == null || toBox == null) continue;
    var from = fromBox.center;
    var to = toBox.center;
    if (endsAtEdges) {
      final way = to - from;
      final leave = _exit(fromBox, way);
      final reach = 1 - _exit(toBox, way);
      if (reach <= leave) continue;
      (from, to) = (from + way * leave, from + way * reach);
    }
    final direction = to - from;
    lines.add((
      from + direction * tail,
      from + direction * head,
      opacity,
      paint ?? fallback,
    ));
  }

  // Lines that follow each other with the same opacity fade as one.
  var start = 0;
  while (start < lines.length) {
    final opacity = lines[start].$3;
    var end = start + 1;
    while (end < lines.length && lines[end].$3 == opacity) {
      end++;
    }
    final run = lines.sublist(start, end);
    canvas.drawFaded(opacity, () {
      for (final (from, to, _, paint) in run) {
        paint(canvas, from, to);
      }
    });
    start = end;
  }
}

/// The share of [way], from the middle of [rect], at which a line leaves it.
double _exit(Rect rect, Offset way) {
  final across = way.dx == 0 ? double.infinity : rect.width / 2 / way.dx.abs();
  final down = way.dy == 0 ? double.infinity : rect.height / 2 / way.dy.abs();
  return min(across, down);
}
