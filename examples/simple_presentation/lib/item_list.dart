import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _colors = [
  Colors.red,
  Colors.orange,
  Colors.yellow,
  Colors.green,
  Colors.blue,
  Colors.indigo,
  Colors.purple,
  Colors.pink,
  Colors.teal,
  Colors.cyan,
];

/// Where the list stands: the whole slide.
final _slot = Slot("item list demo");

/// A row of numbered coloured squares.
final _squares =
    ItemList("item list demo", _slot.onPage, axis: Axis.horizontal, [
      for (var i = 0; i < _colors.length; i++)
        Container(
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            color: _colors[i],
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              "${i + 1}",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
    ]);

class ItemListDemo extends Slide {
  const ItemListDemo();

  @override
  String get id => "ItemListDemo";

  @override
  Widget build(BuildContext context) => SlotBox(_slot, depth: SlotDepth.inPage);

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      ref
        ..plan(const Duration(seconds: 20))
        ..say("A list shows and hides its items by index.");
    });

    yield* ref.stage("visibility", (ref) sync* {
      ref
        ..plan(const Duration(seconds: 30))
        ..say("Each call names the items that should be visible.");
      yield* ref(_squares.visibility([0], 1000.ms));

      yield* ref(_squares.visibility([0, 2, 4, 6, 9], 2000.ms));

      ref.say("Items can come and go in any order.");
      yield* ref(_squares.visibility([1, 2, 3, 4, 5, 6], 2000.ms));

      yield* ref(_squares.visibility([1, 5, 7], 1000.ms));

      ref.say("And all of them at once.");
      yield* ref(_squares.visibility([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], 3000.ms));
    });

    yield* ref.stage("spotlight", (ref) sync* {
      ref.say("A spotlight dims everything except the items you talk about.");
      yield* ref(_squares.spotlight([1, 4, 7], 1000.ms));
    });
    yield* ref.stage("spotlight_off", (ref) sync* {
      ref.say("An empty spotlight brings every item back.");
      yield* ref(_squares.spotlight([], 1000.ms));
    });
  }
}
