import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that gives every one of its [items] a card of its own
/// below the [title]: a band of tiles in one of the deck's colours that
/// the card edge cuts, and the text beside or below it ([CardGrid]).
///
/// The cards fill the page in the grid that gives their text the most
/// room: a few short ones stand side by side as posters, longer ones lie
/// under each other. Every card has the same text size, the largest at
/// which the longest text fits.
///
/// The title is the running heading ([RunningHeading]) and the cards fan
/// out from the middle ([Entrance.card]), following [reveal].
///
/// ```dart
/// CardGridSlide(
///   id: "kinds",
///   title: "Four kinds",
///   items: ["Square", "Circle", "Arch", "Wave"],
/// );
/// ```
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

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) => SlideFrame.titled(
    child: CardGrid(
      items: items,
      entrances: _cards,
      largest: context.slide.largestUnderHeading(context.slide.body),
      picture: (context, index, size) =>
          _TileBand(seed: "$title $index", index: index, size: size),
    ),
  );

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [(Entrance.card, _cards)]);
  }

  late final _cards = TransitionProperties.hiddenList(
    items.length,
    label: "$id card",
  );
}

/// Cards that fill their room, one per text of [items], each with a
/// [picture] band that the card edge cuts and the text beside or below it.
///
/// The grid is the one that gives the text the most room: a few short
/// texts stand side by side as posters with the picture on top, longer
/// ones lie under each other with the picture on the left. Every card has
/// the same text size, the largest at which the longest text fits. A last
/// row with fewer cards stretches them over the whole width.
///
/// [CardGridSlide] and [StepsSlide] are this grid under a heading.
class CardGrid extends StatelessWidget {
  /// Creates a grid of one card per text of [items].
  const CardGrid({
    required this.items,
    required this.picture,
    this.entrances,
    this.largest = 2.4,
    super.key,
  }) : assert(
         entrances == null || entrances.length == items.length,
         "give one entrance per item",
       );

  /// The text of each card, in order.
  final List<String> items;

  /// Builds the band of card [index], which is [size] large: as wide as
  /// the card when it stands on top, as high when it stands on the left.
  final Widget Function(BuildContext context, int index, Size size) picture;

  /// How each card comes in, one per item, or `null` for cards that are
  /// simply there.
  final List<TransitionProperties>? entrances;

  /// The most the text is enlarged, as in [SlideFit.largest]. Under a
  /// heading, give [HeadingLeads.largestUnderHeading].
  final double largest;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final tokens = context.slide;
    return LayoutBuilder(
      builder: (context, constraints) {
        final grid = _CardGrid.best(
          items,
          constraints.biggest,
          style: DefaultTextStyle.of(context).style.merge(tokens.body),
          gap: tokens.spacing.md,
          border: tokens.card.padding.collapsedSize,
          largest: largest,
        );
        return Column(
          spacing: grid.gap,
          children: [
            for (var row = 0; row < grid.rows; row++)
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: grid.gap,
                  children: [
                    for (
                      var index = row * grid.columns;
                      index < items.length && index < (row + 1) * grid.columns;
                      index++
                    )
                      Expanded(child: _card(context, index, grid)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, int index, _CardGrid grid) {
    final tokens = context.slide;
    final onTop = grid.pictureOnTop;
    final card = Container(
      decoration: tokens.card,
      clipBehavior: Clip.antiAlias,
      child: Flex(
        direction: onTop ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox.fromSize(
            size: grid.picture,
            child: ClipRect(child: picture(context, index, grid.picture)),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(grid.padding),
              child: Align(
                alignment: onTop ? Alignment.topLeft : Alignment.centerLeft,
                child: Text(items[index], style: grid.style),
              ),
            ),
          ),
        ],
      ),
    );
    final entrances = this.entrances;
    if (entrances == null) return card;
    return Transition(properties: entrances[index], child: card);
  }
}

/// A band of tiles in one of the deck's colours, as many as fill [size],
/// picked from [seed].
class _TileBand extends StatelessWidget {
  const _TileBand({
    required this.seed,
    required this.index,
    required this.size,
  });

  final String seed;
  final int index;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final random = math.Random(seed.stableHash);
    final background = tokens.shape(index);
    final color = TileDealer(
      random,
      colors: tokens.shapes,
      paper: tokens.surface,
    ).contrasting(background);
    final tile = size.shortestSide;
    return ColoredBox(
      color: background,
      child: OverflowBox(
        alignment: Alignment.topLeft,
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: Flex(
          direction: size.width > size.height ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var at = 0.0; at < size.longestSide; at += tile)
              Tile(
                shape:
                    TileShape.values[random.nextInt(TileShape.values.length)],
                turns: random.nextInt(4),
                color: color,
                size: tile,
              ),
          ],
        ),
      ),
    );
  }
}

/// How the cards of a [CardGrid] are laid out in a room.
class _CardGrid {
  const _CardGrid({
    required this.columns,
    required this.rows,
    required this.gap,
    required this.card,
    required this.picture,
    required this.padding,
    required this.style,
  });

  /// The layout of [items] in [room] with the largest text: every number
  /// of columns that fits is tried, and of those whose text is about as
  /// large the one with full rows and the calmest card shape wins.
  factory _CardGrid.best(
    List<String> items,
    Size room, {
    required TextStyle style,
    required double gap,
    required Size border,
    required double largest,
  }) {
    final most = (room.width / narrowest).floor().clamp(1, 4);
    final grids = [
      for (
        var columns = 1;
        columns <= most && columns <= items.length;
        columns++
      )
        _CardGrid._of(
          items,
          room,
          columns: columns,
          style: style,
          gap: gap,
          border: border,
          largest: largest,
        ),
    ];
    final size = grids.map((grid) => grid.style.fontSize!).reduce(math.max);
    final close = grids.where(
      (grid) => grid.style.fontSize! >= size * RenderSlideFit.step,
    );
    return close.reduce(
      (best, grid) =>
          grid._calm(items.length) < best._calm(items.length) ? grid : best,
    );
  }

  factory _CardGrid._of(
    List<String> items,
    Size room, {
    required int columns,
    required TextStyle style,
    required double gap,
    required Size border,
    required double largest,
  }) {
    final rows = (items.length / columns).ceil();
    final card = Size(
      (room.width - gap * (columns - 1)) / columns,
      (room.height - gap * (rows - 1)) / rows,
    );
    final upright = card.height >= card.width * 0.9;
    final picture = upright
        ? Size(card.width, math.min(card.width, card.height * 0.45))
        : Size(math.min(card.height, card.width * 0.3), card.height);
    final padding = math.min(48.0, card.shortestSide * 0.14);
    final words = upright
        ? Size(card.width, card.height - picture.height)
        : Size(card.width - picture.width, card.height);
    return _CardGrid(
      columns: columns,
      rows: rows,
      gap: gap,
      card: card,
      picture: picture,
      padding: padding,
      style: style.fitting(
        items,
        Size(
          words.width - padding * 2 - border.width,
          words.height - padding * 2 - border.height,
        ),
        largest: largest,
      ),
    );
  }

  /// The narrowest a card may be.
  static const narrowest = 380.0;

  /// The card shape that looks calmest, as width over height.
  static const calmest = 1.4;

  final int columns;
  final int rows;
  final double gap;

  /// The size of a card in a full row.
  final Size card;

  /// The size of the band of tiles: as wide as the card when it stands on
  /// top, as high as the card when it stands on the left.
  final Size picture;

  final double padding;

  /// The style of every card's text.
  final TextStyle style;

  /// Whether the band of tiles stands above the text.
  bool get pictureOnTop => picture.width == card.width;

  /// How far this grid is from calm for [count] cards: a last row with
  /// fewer cards counts most, then how far the cards are from [calmest].
  double _calm(int count) =>
      (count % columns == 0 ? 0 : 10) +
      math.log(card.aspectRatio / calmest).abs();
}
