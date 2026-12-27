import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for a title with bullet points, as large as fits the
/// page: three short points are huge and ten long ones are small but whole.
///
/// With an [image] the points stand beside the picture on a wide page and
/// above it on an upright one.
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
    this.reveal = Reveal.staggered,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The bullet points, in order.
  final List<String> bullets;

  /// A picture shown next to the bullets, if any.
  final ImageProvider? image;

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
    final points = SlideFit(
      largest: 2.6,
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.lg,
        children: [
          for (final (index, bullet) in bullets.indexed)
            Transition(
              properties: _bullets[index],
              child: Bullet(
                bullet,
                leading: BulletMarker.shape(seed: "$title $index", scale: 0.6),
                gap: spacing.lg,
              ),
            ),
        ],
      ),
    );
    return SlideFrame.titled(
      child: image == null
          ? points
          : Flex(
              direction: page.height > page.width
                  ? Axis.vertical
                  : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.xl,
              children: [
                Expanded(flex: 6, child: points),
                Expanded(
                  flex: 5,
                  child: Transition(
                    properties: _picture,
                    child: PictureCard(image),
                  ),
                ),
              ],
            ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      if (image != null) (Entrance.block, [_picture]),
      (Entrance.item, _bullets),
    ]);
  }

  late final _bullets = TransitionProperties.hiddenList(
    bullets.length,
    label: "$id bullet",
  );

  late final _picture = TransitionProperties.hidden(debugLabel: "$id picture");
}
