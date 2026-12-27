import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for a title with bullet points beside a picture: the
/// points start under the heading, as large as fits and no larger than
/// the heading, and a few of them spread over the height. Ten long ones
/// are smaller but whole. Their lines are balanced, so no word stands
/// alone.
///
/// The picture is the [image], or without one a wall of tiles picked from
/// the title. It stands beside the points on a wide page and below them on
/// an upright one. [alt] says what the image shows to who cannot see it.
///
/// The title is the running heading ([RunningHeading]) and the bullets come
/// in as items of a list ([Entrance.item]), following [reveal]: by default
/// the bullets follow once the title reads; with [Reveal.perClick] the
/// first bullet comes with the title and every next one waits for a click.
///
/// ```dart
/// BulletPointSlide(
///   id: "why",
///   title: "Why tiles",
///   bullets: ["Square edges line up", "Gaps show the sea"],
/// );
/// ```
class BulletPointSlide extends Slide {
  /// Creates a slide with [title] above [bullets].
  BulletPointSlide({
    required this.id,
    required this.title,
    required this.bullets,
    this.image,
    this.alt,
    this.reveal = Reveal.staggered,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The bullet points, in order.
  final List<String> bullets;

  /// A picture shown next to the bullets, in place of the wall of tiles.
  final ImageProvider? image;

  /// What the [image] shows, in words, for who cannot see it.
  final String? alt;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final image = this.image;
    final page = MediaQuery.sizeOf(context);
    final upright = page.height > page.width;
    final style = DefaultTextStyle.of(context).style.merge(tokens.body);
    final line = style.fontSize! * (style.height ?? 1.2);
    final mark = style.fontSize! * _markScale;
    final points = SlideFit(
      largest: tokens.largestUnderHeading(style),
      stretch: _spread,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.lg,
        children: [
          for (final (index, bullet) in bullets.indexed)
            Transition(
              properties: _bullets[index],
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: spacing.lg,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: (line - mark) / 2),
                    child: TileMark("$title $index", size: mark),
                  ),
                  Expanded(
                    child: BalancedLines(child: Text(bullet, style: style)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return SlideFrame.titled(
      child: Flex(
        direction: upright ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: spacing.xl,
        children: [
          Expanded(flex: image == null ? 7 : 6, child: points),
          Expanded(
            flex: image == null ? 4 : 5,
            child: Transition(
              properties: _picture,
              child: image == null
                  ? ClipRRect(
                      borderRadius:
                          tokens.card.borderRadius ?? BorderRadius.zero,
                      child: TileWall(
                        title,
                        tile: page.shortestSide / TileWallPage.tilesAcross,
                      ),
                    )
                  : PictureCard(image, alt: alt),
            ),
          ),
        ],
      ),
    );
  }

  /// How large the tile before a point is, as a share of its text size.
  static const _markScale = 0.8;

  /// How many times their own height a few points spread over at most.
  static const _spread = 1.5;

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      if (bullets.isEmpty) (Entrance.block, [_picture]),
      (Entrance.item, _bullets),
    ]);
  }

  late final _bullets = TransitionProperties.hiddenList(
    bullets.length,
    label: "$id bullet",
  );

  /// The picture comes with the first point, so a reveal per click does
  /// not spend a click on it.
  late final _picture =
      _bullets.firstOrNull ??
      TransitionProperties.hidden(debugLabel: "$id picture");
}
