import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for one statement: a poster in a colour picked from the
/// [text], with the text typed out as large as fits, next to a [TileWall]
/// that the page edge cuts.
///
/// The text is laid out once at its full length, so every letter is typed
/// where it ends and nothing moves while it is typed. The text colour is
/// white or ink, whichever reads better on the poster. The wall keeps
/// turning a tile over now and then while the slide is held.
///
/// ```dart
/// BigTextSlide(id: "claim", text: "Every planet starts with one tile.");
/// ```
class BigTextSlide extends Slide {
  /// Creates a slide that types out [text].
  BigTextSlide({required this.id, required this.text});

  @override
  final String id;

  /// The statement typed out on the poster.
  final String text;

  @override
  String get label => text;

  @override
  bool get hasFooter => false;

  /// Its wall keeps turning tiles over between clicks.
  @override
  bool get movesWhileWaiting => true;

  /// The shapes a poster can take: the colours that carry large text.
  static const _posterShapes = [0, 3, 2, 4];

  /// How long typing one letter takes.
  static const _perLetter = Duration(milliseconds: 28);

  /// How long typing the whole text takes: longer for a longer text,
  /// within limits.
  Duration get typing {
    final whole = _perLetter * text.length;
    if (whole < 900.ms) return 900.ms;
    if (whole > 2400.ms) return 2400.ms;
    return whole;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final poster = tokens.shape(
      _posterShapes[text.stableHash % _posterShapes.length],
    );
    return TileWallPage(
      seed: text,
      motion: _wall,
      columns: 2,
      child: ColoredBox(
        color: poster,
        child: Padding(
          padding: tokens.spacing.page.copyWith(right: tokens.spacing.xl),
          child: SlideFit(
            largest: 2.6,
            alignment: Alignment.centerLeft,
            child: LetterText(
              properties: statement,
              style: tokens.display.copyWith(color: tokens.textOn(poster)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "statement",
      (ref) => [
        fork(_wall.turn),
        [
          _wall.enter,
          statement.type(text, typing, curve: Curves.easeOutSine, span: 4),
        ].all(),
      ],
    ),
  ];

  /// The statement, typed out: each letter comes into focus as a soft
  /// front runs along the text.
  late final statement = LetterTextProperties(
    "",
    typeIn: LetterEffect.focusIn(),
    debugLabel: "$id statement",
  );

  late final _wall = TileWallMotion(id);
}
