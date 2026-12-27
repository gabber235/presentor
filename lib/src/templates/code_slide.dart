import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How a line of code arrives: it only fades in, since code that moves is
/// hard to read.
const _line = Entrance(duration: Entrance.fade);

/// A slide template that shows [code] with line numbers on a card, with an
/// optional [title].
///
/// The code is drawn as large as fits the page, so a few lines read from
/// the back row and a long listing still shows whole. No line wraps.
///
/// The card comes in with the first line, and the lines after it follow
/// [reveal]: all at once by default, or line by line with
/// [Reveal.staggered] or [Reveal.perClick].
/// It is colored as [language], and not at all by default. For code that
/// changes or highlights lines while it is shown, use a [SignaledCode].
///
/// ```dart
/// CodeSlide(
///   id: "code",
///   title: "One tile",
///   language: CodeLanguage.dart,
///   code: 'Tile(shape: TileShape.ring, color: blue, size: 64)',
/// );
/// ```
class CodeSlide extends Slide {
  /// Creates a slide that shows [code].
  CodeSlide({
    required this.id,
    required this.code,
    this.title,
    this.reveal = Reveal.together,
    this.language = CodeLanguage.plain,
  });

  @override
  final String id;

  /// The source code shown, with line breaks.
  final String code;

  /// The heading above the code, if any.
  final String? title;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  /// How the code is colored.
  final CodeLanguage language;

  late final List<List<CodeToken>> _lines = language.highlight(
    code.trimRight(),
  );

  @override
  String? get label => title;

  @override
  String? get heading => title;

  /// The most the code is enlarged from [SlideTheme.code].
  static const _largest = 3.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final colors = CodeColors.of(context);
    final digits = "${_lines.length}".length;
    final padding = tokens.spacing.lg;
    final card = LayoutBuilder(
      builder: (context, constraints) {
        final base = DefaultTextStyle.of(context).style.merge(tokens.code);
        final style = base.copyWith(
          fontSize:
              base.fontSize! *
              _scaleIn(
                constraints.biggest,
                base,
                padding,
                title == null
                    ? _largest
                    : math.min(_largest, tokens.largestUnderHeading(base)),
              ),
        );
        return Center(
          child: Transition(
            properties: _card,
            child: Container(
              decoration: tokens.card,
              padding: EdgeInsets.all(padding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, line) in _lines.indexed)
                    _entering(
                      index,
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: "${"${index + 1}".padLeft(digits)}$_gutter",
                              style: TextStyle(color: colors.comment),
                            ),
                            line.span(colors, style),
                          ],
                        ),
                        style: style,
                        softWrap: false,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (title == null) return SlideFrame(child: card);
    return SlideFrame.titled(child: card);
  }

  /// The room between a line number and its line.
  static const _gutter = "  ";

  /// How much larger than [style] the code is drawn to fill [room], less
  /// the [padding] of the card, up to [largest]: every line whole, none
  /// wrapped.
  double _scaleIn(Size room, TextStyle style, double padding, double largest) {
    final digits = "${_lines.length}".length;
    final painter = TextPainter(
      text: TextSpan(
        text: [
          for (final line in code.trimRight().split("\n"))
            "${" " * digits}$_gutter$line",
        ].join("\n"),
        style: style,
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final natural = painter.size;
    painter.dispose();
    // Every line is laid out by itself and rounds its height up.
    final inside = Size(
      room.width - padding * 2 - 4,
      room.height - padding * 2 - 4 - _lines.length,
    );
    if (natural.isEmpty || inside.isEmpty || !inside.isFinite) return 1;
    return math.min(
      largest,
      math.min(inside.width / natural.width, inside.height / natural.height),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  /// Line [index] with its entrance: the first comes with the card, every
  /// later one by itself.
  Widget _entering(int index, Widget line) => index == 0
      ? line
      : Transition(properties: _later[index - 1], child: line);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      (Entrance.frame, [_card]),
      for (final transition in _later) (_line, [transition]),
    ]);
  }

  /// The card, which brings the first line with it.
  late final _card = TransitionProperties.hidden(debugLabel: "$id card");

  /// The lines after the first.
  late final List<TransitionProperties> _later =
      TransitionProperties.hiddenList(_lines.length - 1, label: "$id line");
}
