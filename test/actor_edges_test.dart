import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// A board of 400 by 300 in the top left corner of the world, which draws
/// the lines between the dots that stand in it.
class _Board {
  _Board(
    List<ActorEdge> Function(_Board board) edges, {
    this.endsAtEdges = false,
  }) {
    actor = BoxActor(
      "board",
      const Place.rect(Rect.fromLTWH(0, 0, 400, 300)),
      (context) => ActorEdges(
        edges: edges(this),
        endsAtEdges: endsAtEdges,
        paintEdge: (canvas, from, to) => painted.add((from, to)),
      ),
    );
  }

  final bool endsAtEdges;
  late final BoxActor actor;
  final painted = <(Offset, Offset)>[];
  final dots = <BoxActor>[];

  /// A dot of 20 by 20 in the board with its corner at [corner].
  BoxActor dot(Offset corner) {
    final dot = BoxActor(
      "dot ${dots.length}",
      Place.at(corner),
      (context) => const SizedBox(width: 20, height: 20),
      parent: actor,
    );
    dots.add(dot);
    return dot;
  }

  /// Shows the board with its dots and gives the signals it is shown with.
  Future<Signals> show(WidgetTester tester) async {
    final cast = [actor, ...dots];
    final signals = Signals()..set(Cast.onStage, Cast(cast));
    for (final actor in cast) {
      signals.set(actor.presence, 1.0);
    }
    await tester.pumpWidget(presentationHarness(signals, const World()));
    return signals;
  }
}

void main() {
  testWidgets("draws a line between the centers of two actors", (tester) async {
    late BoxActor a;
    late BoxActor b;
    final board = _Board((board) => [ActorEdge(a, b)]);
    a = board.dot(const Offset(10, 10));
    b = board.dot(const Offset(110, 10));
    await board.show(tester);

    expect(board.painted.last, (
      const Offset(20, 20),
      const Offset(120, 20),
    ), reason: "An edge should run from center to center");
  });

  testWidgets("ends at the edges of the actors' boxes when asked, and draws "
      "its progress along that part", (tester) async {
    late BoxActor a;
    late BoxActor b;
    late BoxActor c;
    final half = EdgeProperties.constant(startValue: 0, endValue: 0.5);
    final board = _Board(
      (board) => [ActorEdge(a, b), ActorEdge(a, c, progress: half)],
      endsAtEdges: true,
    );
    a = board.dot(const Offset(10, 10));
    b = board.dot(const Offset(110, 110));
    c = board.dot(const Offset(210, 10));
    await board.show(tester);

    expect(
      board.painted.sublist(board.painted.length - 2),
      [
        (const Offset(30, 30), const Offset(110, 110)),
        (const Offset(30, 20), const Offset(120, 20)),
      ],
      reason: "A line leaves a box where it crosses its edge, also on a slant",
    );
  });

  testWidgets("draws only the part between tail and head progress", (
    tester,
  ) async {
    late BoxActor a;
    late BoxActor b;
    final half = EdgeProperties.constant(startValue: 0.25, endValue: 0.75);
    final hidden = EdgeProperties.constant();
    final board = _Board(
      (board) => [
        ActorEdge(a, b, progress: half),
        ActorEdge(b, a, progress: hidden),
      ],
    );
    a = board.dot(const Offset(10, 10));
    b = board.dot(const Offset(110, 10));
    await board.show(tester);

    expect(
      board.painted.toSet(),
      {(const Offset(45, 20), const Offset(95, 20))},
      reason:
          "A quarter to three quarters should be drawn, and an edge "
          "without progress not at all",
    );
  });

  testWidgets("follows an actor in the frame it moves", (tester) async {
    late BoxActor a;
    late BoxActor b;
    final board = _Board((board) => [ActorEdge(a, b)]);
    a = board.dot(const Offset(10, 10));
    b = board.dot(const Offset(110, 10));
    final signals = await board.show(tester);

    signals.set(b.place, const Place.at(Offset(110, 110)).inside(board.actor));
    await tester.pump();

    expect(board.painted.last, (
      const Offset(20, 20),
      const Offset(120, 120),
    ), reason: "The edge should be painted again where the world laid b out");
  });

  testWidgets("an edge with a painter of its own is drawn by it", (
    tester,
  ) async {
    late BoxActor a;
    late BoxActor b;
    final own = <(Offset, Offset)>[];
    final board = _Board(
      (board) => [
        ActorEdge(a, b),
        ActorEdge(b, a, paint: (canvas, from, to) => own.add((from, to))),
      ],
    );
    a = board.dot(const Offset(10, 10));
    b = board.dot(const Offset(110, 10));
    await board.show(tester);

    expect(board.painted.toSet(), {
      (const Offset(20, 20), const Offset(120, 20)),
    });
    expect(own.toSet(), {(const Offset(120, 20), const Offset(20, 20))});
  });
}
