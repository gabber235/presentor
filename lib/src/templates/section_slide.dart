import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that opens a new part of a deck: a band of tiles along
/// the top edge and the [title] as large as fits below it, with an optional
/// [subtitle].
///
/// An optional [kicker], such as "Part B", stands in a round window that
/// hangs over the lower edge of the band. The band comes in tile by tile
/// and keeps turning a tile over now and then while the slide is held.
///
/// ```dart
/// SectionSlide(id: "sea", title: "The sea", kicker: "Part 2");
/// ```
class SectionSlide extends Slide {
  /// Creates a section slide with [title].
  SectionSlide({
    required this.id,
    required this.title,
    this.kicker,
    this.subtitle,
  });

  @override
  final String id;

  /// The name of the new part.
  final String title;

  /// A few words that count the part, such as "Part B".
  final String? kicker;

  /// A line below the title, if any.
  final String? subtitle;

  @override
  String get label => title;

  @override
  bool get hasFooter => false;

  /// Its band keeps turning tiles over between clicks.
  @override
  bool get movesWhileWaiting => true;

  /// How many rows of tiles the band has.
  static const _rows = 2;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final kicker = this.kicker;
    final subtitle = this.subtitle;
    final page = MediaQuery.sizeOf(context);
    final tile = page.shortestSide / TileWallPage.tilesAcross;
    final band = tile * _rows;
    final window = tile * 1.5;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: band,
          child: ConsumerBuilder(
            builder: (context, ref) => TileWall(
              title,
              tile: tile,
              time: ref.watch(_wall.time),
              shown: ref.watch(_wall.shown),
            ),
          ),
        ),
        Positioned.fill(
          top: band + (kicker == null ? 0 : window / 2),
          child: Padding(
            padding: spacing.page.copyWith(top: spacing.lg),
            child: Transition(
              properties: _words,
              child: SlideFit(
                largest: 3,
                alignment: Alignment.bottomLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: tokens.display),
                    if (subtitle != null) ...[
                      SizedBox(height: spacing.sm),
                      Text(subtitle, style: tokens.subtitle),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (kicker != null)
          Positioned(
            left: spacing.page.left,
            top: band - window / 2,
            width: window,
            height: window,
            child: Transition(
              properties: _kicker,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(window * 0.16),
                  child: FittedBox(
                    child: Text(
                      kicker,
                      style: tokens.heading.copyWith(color: tokens.accent),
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
      "section",
      (ref) => [
        fork(_wall.turn),
        [
          _wall.enter,
          [
            [_words].enter(Entrance.block),
            if (kicker != null) [_kicker].enter(Entrance.pop),
          ].inTurn().delayed(300.ms),
        ].all(),
      ],
    ),
  ];

  late final _wall = TileWallMotion(id);

  late final _words = TransitionProperties.hidden(debugLabel: "$id words");

  late final _kicker = TransitionProperties.hidden(debugLabel: "$id kicker");
}
