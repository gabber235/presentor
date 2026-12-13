import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Where the graph stands: the whole slide.
final _boardSlot = Slot("network graph");

/// The board the nodes and the message stand in. It draws the edges.
final BoxActor _board = BoxActor(
  "network graph",
  _boardSlot.onPage,
  (context) => _graphProperties.edgeView(color: Colors.blue[300]!, width: 2.0),
);

/// The colour and letter of every node.
final _looks = [
  (Colors.red[400]!, "A"),
  (Colors.orange[400]!, "B"),
  (Colors.yellow[600]!, "C"),
  (Colors.green[400]!, "D"),
  (Colors.blue[400]!, "E"),
  (Colors.purple[400]!, "F"),
];

final GraphProperties _graphProperties = GraphProperties(
  board: _board,
  node: (context, index) =>
      _NetworkNode(color: _looks[index].$1, label: _looks[index].$2),
  nodeCount: 6,
  edges: [
    (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0), // Ring
    (0, 3), (1, 4), (2, 5), // Cross connections
  ],
  debugLabel: "network_graph",
  constraint: BoxConstraints.loose(const Size(800, 600)),
  iterations: 200,
  seed: 41,
);

final _nodes = _graphProperties.nodes;
final _message = BoxActor(
  "message",
  const Place.align(Alignment.center),
  (context) => const _MessageIcon(),
  parent: _board,
  order: 1,
);

class GraphDemo extends Slide {
  const GraphDemo();

  @override
  String get id => "GraphDemo";

  @override
  Widget build(BuildContext context) => SlotBox(_boardSlot);

  @override
  Turn turn(AnimationRef ref) =>
      Turn.slide(beside: [_board.fadeIn(duration: Duration.zero)]);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("first_route", (ref) sync* {
      yield* ref(
        _graphProperties.visibility({
          for (final node in [1, 2, 4, 5]) _nodes[node],
          _message,
        }),
      );

      var currentIndex = -1;
      final handle = ref.loop("message", () {
        final possibleIndices = _nodes.length.indices
            .where(
              (index) =>
                  index != currentIndex &&
                  _graphProperties.isNodeVisible(ref, index),
            )
            .toList();

        final connectedIndecies = possibleIndices.where((index) {
          final edges = ref.read(_graphProperties.wiring).edgeLayout.edges;
          return edges.contains((currentIndex, index)) ||
              edges.contains((index, currentIndex));
        }).toList();

        final nextIndex =
            connectedIndecies.randomOrNull() ?? possibleIndices.randomOrNull();
        if (nextIndex == null) {
          return _message.to(
            const Place.align(Alignment.center),
            1000.ms,
            arc: true,
          );
        }
        currentIndex = nextIndex;

        return _message.to(
          Place.beside(_nodes[currentIndex]),
          1000.ms,
          arc: true,
        );
      });

      yield handle;
    });

    yield* ref.stage("second_route", (ref) sync* {
      yield* ref(
        _graphProperties.visibility({
          for (final node in [0, 2, 4, 5]) _nodes[node],
          _message,
        }),
      );
    });

    yield* ref.stage("every_node", (ref) sync* {
      yield* ref(_graphProperties.visibility({..._nodes, _message}));
    });
  }
}

class _NetworkNode extends StatelessWidget {
  const _NetworkNode({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
    );
  }
}

/// The message that travels the graph: an envelope on a tile.
class _MessageIcon extends StatelessWidget {
  const _MessageIcon();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final color = tokens.shape(1);
    return Container(
      width: 58,
      height: 42,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.mail_rounded, color: tokens.textOn(color), size: 28),
    );
  }
}
