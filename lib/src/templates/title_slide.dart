import "package:clock/clock.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The opening slide of a deck: the [title] as large as fits on a panel in
/// the deck's first colour, with the [subtitle], the [date] and the
/// [authors], next to a [TileWall] that the page edge cuts.
///
/// The wall comes in tile by tile while the words rise, and keeps turning a
/// tile over now and then while the slide is held.
///
/// ```dart
/// TitleSlide(
///   id: "title",
///   title: "Tiles make the planet",
///   subtitle: "How one square shape draws a whole world",
///   authors: ["Robin Vos"],
/// );
/// ```
class TitleSlide extends Slide {
  /// Creates the opening slide of a deck called [title].
  TitleSlide({
    required this.id,
    required this.title,
    this.subtitle,
    this.authors = const [],
    this.date,
    this.artwork,
  });

  @override
  final String id;

  /// The name of the talk.
  final String title;

  /// The line below the title, if any.
  final String? subtitle;

  /// The names shown at the bottom, if any.
  final List<String> authors;

  /// The date line, such as "12 March 2027". Today's date as day, month and
  /// year when `null`, and no date line when empty.
  final String? date;

  /// A widget shown in the round window of the tile wall, or no window
  /// when `null`.
  final Widget? artwork;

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
    final panel = tokens.shapes.first;
    final ink = tokens.textOn(panel);
    final soft = ink.withValues(alpha: 0.85);
    final subtitle = this.subtitle;
    final date = this.date ?? clock.now().dayMonthYear;
    final credits = [if (date.isNotEmpty) date, ?authors.join(", ").orNull];
    final page = MediaQuery.sizeOf(context);
    return TileWallPage(
      seed: title,
      motion: _wall,
      window: artwork,
      child: ColoredBox(
        color: panel,
        child: Padding(
          padding: spacing.page.copyWith(right: spacing.xl),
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
                        // Non breaking hyphens keep words such as
                        // "IP-Adressen" whole.
                        Text(
                          title.replaceAll("-", "\u2011"),
                          style: tokens.display.copyWith(color: ink),
                        ),
                        if (subtitle != null) ...[
                          SizedBox(height: spacing.md),
                          Text(
                            subtitle,
                            style: tokens.subtitle.copyWith(color: soft),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (credits.isNotEmpty) ...[
                SizedBox(height: spacing.lg),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: page.height * 0.24),
                  child: Transition(
                    properties: _credits,
                    child: SlideFit(
                      largest: 1,
                      alignment: Alignment.bottomLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in credits)
                            Text(
                              line,
                              style: tokens.small
                                  .readableOn(page)
                                  .copyWith(color: soft),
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
    );
  }

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "title",
      (ref) => [
        fork(_wall.turn),
        [
          _wall.enter,
          [
            [_words].enter(Entrance.block),
            [_credits].enter(Entrance.item),
          ].inTurn().delayed(250.ms),
        ].all(),
      ],
    ),
  ];

  late final _wall = TileWallMotion(id);

  late final _words = TransitionProperties.hidden(debugLabel: "$id words");

  late final _credits = TransitionProperties.hidden(debugLabel: "$id credits");
}

extension on DateTime {
  /// The date as day/month/year, such as `05/01/2026`.
  String get dayMonthYear {
    String twoDigits(int value) => value.toString().padLeft(2, "0");
    return "${twoDigits(day)}/${twoDigits(month)}/$year";
  }
}

extension on String {
  /// This text, or `null` when it is empty.
  String? get orNull => isEmpty ? null : this;
}
