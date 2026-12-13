import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that opens a new part of a deck.
///
/// Shows a band of two rows of tiles along the top edge, and in the bottom left an
/// optional [kicker] such as "Part B" as a chip, the [title] one and a half
/// times the size of a slide title, and an optional [subtitle].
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

  /// A short label above the title, such as "Part B".
  final String? kicker;

  /// A line below the title, if any.
  final String? subtitle;

  @override
  String get label => title;

  @override
  bool get hasFooter => false;

  /// The size of the tiles of the band along the top.
  static const _tile = 160.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final kicker = this.kicker;
    final subtitle = this.subtitle;
    final width = MediaQuery.sizeOf(context).width;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: _tile * 2,
          width: width,
          // The last column runs off the edge rather than leaving a gap.
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              maxWidth: double.infinity,
              child: TileWall(
                title,
                columns: (width / _tile).ceil(),
                rows: 2,
                tile: _tile,
              ),
            ),
          ),
        ),
        Expanded(
          child: SlideFrame(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kicker != null) ...[
                  Transition(
                    properties: _kickerTransition,
                    child: SlideChip(kicker),
                  ),
                  SizedBox(height: tokens.spacing.md),
                ],
                Transition(
                  properties: _titleTransition,
                  child: Text(
                    title,
                    style: tokens.display.copyWith(
                      fontSize: (tokens.title.fontSize ?? 57) * 1.5,
                      height: 1.1,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: tokens.spacing.md),
                  Transition(
                    properties: _subtitleTransition,
                    child: Text(subtitle, style: tokens.subtitle),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* Reveal.staggered.play(ref, [
      if (kicker != null) (Entrance.pop, [_kickerTransition]),
      (Entrance.block, [_titleTransition]),
      if (subtitle != null) (Entrance.item, [_subtitleTransition]),
    ]);
  }

  late final _kickerTransition = TransitionProperties.hidden(
    debugLabel: "section_slide_kicker",
  );

  late final _titleTransition = TransitionProperties.hidden(
    debugLabel: "section_slide_title",
  );

  late final _subtitleTransition = TransitionProperties.hidden(
    debugLabel: "section_slide_subtitle",
  );
}
