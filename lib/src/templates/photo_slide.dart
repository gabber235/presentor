import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that gives the whole page to one photo: the [image]
/// fills the page to its edges, and the optional [title] and [caption]
/// stand on a card in the lower left corner.
///
/// The photo drifts very slowly while the slide is held, so a long hold
/// stays alive. For a diagram or a screenshot that must show whole, use an
/// [ImageSlide].
///
/// ```dart
/// PhotoSlide(
///   id: "village",
///   image: AssetImage("assets/village.jpg"),
///   title: "The village",
/// );
/// ```
class PhotoSlide extends Slide {
  /// Creates a slide filled by [image].
  PhotoSlide({
    required this.id,
    required this.image,
    this.title,
    this.caption,
    this.alt,
  });

  @override
  final String id;

  /// The photo that fills the page.
  final ImageProvider image;

  /// A few words on the card, if any.
  final String? title;

  /// A line below the title, such as where or when, if any.
  final String? caption;

  /// What the photo shows, in words, for who cannot see it.
  final String? alt;

  @override
  String? get label => title ?? caption;

  @override
  bool get hasFooter => false;

  /// Its photo keeps drifting between clicks.
  @override
  bool get movesWhileWaiting => true;

  /// How many seconds the photo takes to drift out and back.
  static const drifting = 48.0;

  /// How much larger than the page the photo is drawn at most, so it can
  /// drift without showing an edge.
  static const zoom = 1.1;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final title = this.title;
    final caption = this.caption;
    final page = MediaQuery.sizeOf(context);
    final upright = page.height > page.width;
    final edge = spacing.page.left * 0.6;
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: ConsumerBuilder(
            builder: (context, ref) {
              final turn = ref.watch(_drift) * 2 * math.pi;
              return Transform.scale(
                scale: 1 + (zoom - 1) * (0.5 - 0.5 * math.cos(turn)),
                alignment: Alignment(math.sin(turn) * 0.6, -0.4),
                child: Image(
                  image: image,
                  fit: BoxFit.cover,
                  semanticLabel: alt,
                ),
              );
            },
          ),
        ),
        if (title != null || caption != null)
          Positioned(
            left: edge,
            bottom: edge,
            width: math.min(page.width - edge * 2, upright ? page.width : 1100),
            height: page.height * (upright ? 0.24 : 0.32),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Transition(
                properties: _card,
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: tokens.card.borderRadius,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.lg,
                    vertical: spacing.md,
                  ),
                  child: SlideFit(
                    largest: 1,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null) Text(title, style: tokens.title),
                        if (caption != null)
                          Text(
                            caption,
                            style: tokens.small
                                .readableOn(page)
                                .copyWith(color: tokens.muted),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "photo",
      (ref) => [
        fork(
          _drift(
            1,
            Duration(milliseconds: (drifting * 1000).round()),
            from: 0,
            curve: Curves.linear,
          ).loop(),
        ),
        [_card].enter(Entrance.block).delayed(300.ms),
      ],
    ),
  ];

  late final _drift = Signal.constant(0.0, debugLabel: "$id drift");

  late final _card = TransitionProperties.hidden(debugLabel: "$id card");
}
