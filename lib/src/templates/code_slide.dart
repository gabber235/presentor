import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How a line of code arrives: it only fades in, since code that moves is
/// hard to read.
const _line = Entrance(duration: Entrance.fade);

/// A slide template that shows [code] with line numbers in a card, with an
/// optional [title].
///
/// The code is split into lines that enter following [reveal]: all at once
/// by default, or line by line with [Reveal.staggered] or [Reveal.perClick].
/// It is colored as [language], and not at all by default. For code that
/// changes or highlights lines while it is shown, use a [SignaledCode].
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final colors = CodeColors.of(context);
    final digits = "${_lines.length}".length;
    final number = tokens.code.copyWith(color: colors.comment);
    final card = SlideCard(
      padding: EdgeInsets.all(tokens.spacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, line) in _lines.indexed)
            Transition(
              properties: _lineTransitions[index],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("${index + 1}".padLeft(digits), style: number),
                  SizedBox(width: tokens.code.fontSize),
                  Text.rich(
                    line.span(colors, tokens.code),
                    style: tokens.code,
                    softWrap: false,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return SlideFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            SlotBox(headingRow, of: runningHeading),
            SizedBox(height: tokens.spacing.xl),
          ],
          Flexible(child: card),
        ],
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* reveal.play(ref, [
      for (final transition in _lineTransitions) (_line, [transition]),
    ]);
  }

  late final List<TransitionProperties> _lineTransitions = List.generate(
    _lines.length,
    (i) => TransitionProperties.hidden(debugLabel: "code_slide_line_$i"),
  );
}
