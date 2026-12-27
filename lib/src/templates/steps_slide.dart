import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for things done in order: every one of the [steps] is
/// a card with its number, large, in a colour of its own, below the
/// [title] ([CardGrid]).
///
/// A few short steps stand side by side, longer ones lie under each other.
/// Each step waits for a click by default, so it can be talked about; set
/// [reveal] to bring them in without input.
///
/// ```dart
/// StepsSlide(
///   id: "recipe",
///   title: "Make a planet",
///   steps: ["Pick a tile", "Give it a colour", "Repeat"],
/// );
/// ```
class StepsSlide extends Slide {
  /// Creates the numbered [steps] below [title].
  StepsSlide({
    required this.id,
    required this.title,
    required this.steps,
    this.reveal = Reveal.perClick,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// What to do, in order. The numbers are added.
  final List<String> steps;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return SlideFrame.titled(
      child: CardGrid(
        items: steps,
        entrances: _cards,
        largest: tokens.largestUnderHeading(tokens.body),
        picture: (context, index, size) {
          final color = tokens.shape(index);
          return ColoredBox(
            color: color,
            child: Padding(
              padding: EdgeInsets.all(size.shortestSide * 0.16),
              child: FittedBox(
                alignment: Alignment.centerLeft,
                child: Text(
                  "${index + 1}",
                  style: tokens.numbers.copyWith(color: tokens.textOn(color)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [(Entrance.card, _cards)]);
  }

  late final _cards = TransitionProperties.hiddenList(
    steps.length,
    label: "$id step",
  );
}
