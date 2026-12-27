import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template for one statement: a poster in a color picked from the
/// [text], with the text typed out large, next to a [TileWall].
///
/// The text is laid out once at its full length, so every letter is typed
/// where it ends and nothing moves while it is typed. The text color is
/// white or ink, whichever reads better on the poster.
class BigTextSlide extends Slide {
  /// Creates a slide that types out [text].
  BigTextSlide({
    required this.id,
    required this.text,
    this.maxWidth = 1200,
    this.textStyle,
    this.typingDuration = const Duration(milliseconds: 1300),
    this.typingCurve = Curves.easeOutSine,
  });

  @override
  final String id;

  /// The statement typed out on the poster.
  final String text;

  /// The widest the text may be laid out, in logical pixels.
  final double maxWidth;

  /// The style of the text, or the theme's display style without one.
  final TextStyle? textStyle;

  /// How long typing the whole text takes.
  final Duration typingDuration;

  /// The easing of the typing.
  final Curve typingCurve;

  @override
  bool get hasFooter => false;

  /// The shapes a poster can take: the colors that carry large text.
  static const _posterShapes = [0, 3, 2, 4];

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final poster = tokens.shape(
      _posterShapes[text.stableHash % _posterShapes.length],
    );
    final style = (textStyle ?? tokens.display).copyWith(
      color: tokens.textOn(poster),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ColoredBox(
            color: poster,
            child: Padding(
              padding: tokens.spacing.page.copyWith(right: tokens.spacing.xl),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: LetterText(properties: statement, style: style),
                ),
              ),
            ),
          ),
        ),
        FittedBox(child: TileWall(text, columns: 2)),
      ],
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "statement",
      (ref) => [
        statement.type(text, typingDuration, curve: typingCurve, span: 4),
      ],
    ),
  ];

  /// The statement, typed out: each letter comes into focus as a soft
  /// front runs along the text.
  late final statement = LetterTextProperties(
    "",
    typeIn: LetterEffect.focusIn(),
    debugLabel: "statement",
  );
}
