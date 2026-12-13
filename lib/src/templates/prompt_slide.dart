import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How the [PromptSlide.items] are marked.
enum PromptItems {
  /// Numbered, for things to do in order.
  steps,

  /// Shape bullets, for points without an order.
  points,
}

/// A slide template for a question or task the class works on: the
/// [prompt] large on the left, the [items] below it and a [TileWall] along
/// the right edge.
///
/// The prompt enters from the top and the items from the bottom, following
/// [reveal], like a [BulletPointSlide].
class PromptSlide extends Slide {
  /// Creates a slide that asks [prompt].
  PromptSlide({
    required this.id,
    required this.prompt,
    this.items = const [],
    this.marks = PromptItems.points,
    this.reveal = Reveal.staggered,
  });

  @override
  final String id;

  /// The question or task, shown large.
  final String prompt;

  /// The lines below the prompt, such as steps or hints.
  final List<String> items;

  /// How the items are marked: numbered or with bullets.
  final PromptItems marks;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  /// The size of one tile of the wall, so four rows end above the footer.
  static const _tile = 248.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final page = spacing.page;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: page.copyWith(right: spacing.xl * 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                Transition(
                  properties: _promptTransition,
                  child: Text(prompt, style: tokens.display),
                ),
                SizedBox(height: spacing.xl),
                for (final (index, item) in items.indexed)
                  Padding(
                    padding: EdgeInsets.only(bottom: spacing.md),
                    child: Transition(
                      properties: _itemTransitions[index],
                      child: switch (marks) {
                        PromptItems.steps => _Step(
                          number: index + 1,
                          text: item,
                          color: tokens.shapes[index % tokens.shapes.length],
                        ),
                        PromptItems.points => Bullet(
                          item,
                          leading: BulletMarker.shape(seed: "$prompt $index"),
                          gap: spacing.md,
                        ),
                      },
                    ),
                  ),
                const Spacer(),
              ],
            ),
          ),
        ),
        SizedBox(
          width: _tile * 2,
          height: _tile * 4,
          child: TileWall(prompt, columns: 2, rows: 4, tile: _tile),
        ),
      ],
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      (Entrance.block, [_promptTransition]),
      (Entrance.item, _itemTransitions),
    ]);
  }

  late final _promptTransition = TransitionProperties.hidden(
    debugLabel: "prompt_slide_prompt",
  );

  late final List<TransitionProperties> _itemTransitions = List.generate(
    items.length,
    (i) => TransitionProperties.hidden(debugLabel: "prompt_slide_item_$i"),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text, required this.color});

  final int number;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final body = tokens.body;
    final size = (body.fontSize ?? 32) * 1.3;
    final line = (body.fontSize ?? 32) * (body.height ?? 1.2);
    // Centers the shorter of the badge and the first line on the other.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: tokens.spacing.md,
      children: [
        Padding(
          padding: EdgeInsets.only(top: math.max(0, (line - size) / 2)),
          child: StepBadge("$number", color: color, size: size),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: math.max(0, (size - line) / 2)),
            child: Text(text, style: body),
          ),
        ),
      ],
    );
  }
}

/// A slide template that gives every one of its [items] a card of its own,
/// two per row below the [title], each led by a large [TileMark].
///
/// The title is the running heading ([RunningHeading]) and the cards come in from the
/// bottom, following [reveal].
class CardGridSlide extends Slide {
  /// Creates a grid of [items] below [title].
  CardGridSlide({
    required this.id,
    required this.title,
    required this.items,
    this.reveal = Reveal.staggered,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The text of each card, in order.
  final List<String> items;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  /// Cards per row.
  static const _columns = 2;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final rows = (items.length / _columns).ceil();
    return SlideFrame.titled(
      child: Column(
        spacing: spacing.md,
        children: [
          for (var row = 0; row < rows; row++)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: spacing.md,
                children: [
                  for (var column = 0; column < _columns; column++)
                    Expanded(
                      child: switch (row * _columns + column) {
                        final index when index < items.length => Transition(
                          properties: _cardTransitions[index],
                          child: _GridCard(
                            seed: "$title $index",
                            text: items[index],
                          ),
                        ),
                        _ => const SizedBox(),
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* reveal.play(ref, [(Entrance.card, _cardTransitions)]);
  }

  late final List<TransitionProperties> _cardTransitions = List.generate(
    items.length,
    (i) => TransitionProperties.hidden(debugLabel: "card_grid_slide_card_$i"),
  );
}

class _GridCard extends StatelessWidget {
  const _GridCard({required this.seed, required this.text});

  final String seed;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return SlideCard(
      padding: EdgeInsets.all(tokens.spacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: tokens.spacing.lg,
        children: [
          TileMark(seed, size: 88),
          Expanded(child: Text(text, style: tokens.body)),
        ],
      ),
    );
  }
}
