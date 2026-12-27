import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that ends a deck, the mirror of the [TitleSlide]: a
/// [TileWall] that the page edge cuts, and beside it the [title], such as
/// "Thank you!", as large as fits, with an optional [subtitle] and
/// [details] such as contact information or links.
///
/// The wall comes in tile by tile and keeps turning a tile over now and
/// then while the slide is held, which a closing slide often is for a long
/// time. A small [PresentorCredit] sits at the bottom edge unless the deck
/// turns it off with `Deck(credit: false)`.
///
/// ```dart
/// ClosingSlide(
///   id: "closing",
///   title: "Thank you!",
///   subtitle: "Questions?",
///   details: ["robin@example.com"],
/// );
/// ```
class ClosingSlide extends Slide {
  /// Creates a closing slide with [title].
  ClosingSlide({
    required this.id,
    required this.title,
    this.subtitle,
    this.details = const [],
  });

  @override
  final String id;

  /// The large text, such as a thank you.
  final String title;

  /// A line below the title, if any.
  final String? subtitle;

  /// Lines below, such as contact details or links.
  final List<String> details;

  @override
  String get label => title;

  @override
  bool get hasFooter => false;

  /// Its wall keeps turning tiles over between clicks.
  @override
  bool get movesWhileWaiting => true;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final subtitle = this.subtitle;
    final page = MediaQuery.sizeOf(context);
    return TileWallPage(
      seed: title,
      motion: _wall,
      wallFirst: true,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: spacing.page,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Transition(
                      properties: _words,
                      child: SlideFit(
                        largest: 2.2,
                        alignment: Alignment.centerLeft,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: tokens.display),
                            if (subtitle != null) ...[
                              SizedBox(height: spacing.md),
                              Text(subtitle, style: tokens.subtitle),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    SizedBox(height: spacing.lg),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: page.height * 0.24,
                      ),
                      child: Transition(
                        properties: _details,
                        child: SlideFit(
                          largest: 1,
                          alignment: Alignment.bottomLeft,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: spacing.xs,
                            children: [
                              for (final detail in details)
                                Text(
                                  detail,
                                  style: tokens.small
                                      .readableOn(page)
                                      .copyWith(color: tokens.muted),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Positioned(
            left: spacing.page.left,
            bottom: PresentorCredit.bottomInset,
            child: const PresentorCredit(),
          ),
        ],
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "closing",
      (ref) => [
        fork(_wall.turn),
        [
          _wall.enter,
          [
            [_words].enter(Entrance.block),
            if (details.isNotEmpty) [_details].enter(Entrance.item),
          ].inTurn().delayed(250.ms),
        ].all(),
      ],
    ),
  ];

  late final _wall = TileWallMotion(id);

  late final _words = TransitionProperties.hidden(debugLabel: "$id words");

  late final _details = TransitionProperties.hidden(debugLabel: "$id details");
}
