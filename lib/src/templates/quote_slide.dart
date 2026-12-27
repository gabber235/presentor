import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that shows what someone said: two large quotation
/// marks in the deck's colours, the [quote] as large as fits, and below it
/// the [attribution].
///
/// With an [image], such as a portrait, the picture fills the side of the
/// page (the top on an upright one) and the page edge cuts it.
///
/// ```dart
/// QuoteSlide(
///   id: "quote",
///   quote: "A tile is the smallest picture that still means something.",
///   attribution: "Robin Vos",
/// );
/// ```
class QuoteSlide extends Slide {
  /// Creates a slide that shows [quote].
  QuoteSlide({
    required this.id,
    required this.quote,
    this.attribution,
    this.image,
    this.alt,
  });

  @override
  final String id;

  /// The quoted text, without quotation marks.
  final String quote;

  /// Who said it, shown below the quote, if anyone.
  final String? attribution;

  /// A picture beside the quote, such as a portrait, if any.
  final ImageProvider? image;

  /// What the picture shows, in words, for who cannot see it.
  final String? alt;

  @override
  String get label => quote;

  /// The share of the page the picture takes.
  static const _pictureShare = 0.38;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final attribution = this.attribution;
    final image = this.image;
    final page = MediaQuery.sizeOf(context);
    final upright = page.height > page.width;
    final mark = page.shortestSide * 0.13;
    final words = Padding(
      padding: spacing.page,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: mark * 0.16,
            children: [
              for (final (index, properties) in _marks.indexed)
                Transition(
                  properties: properties,
                  child: CustomPaint(
                    size: Size(mark * 0.8, mark),
                    painter: _QuotationMark(tokens.shape(index)),
                  ),
                ),
            ],
          ),
          SizedBox(height: spacing.lg),
          Expanded(
            child: Transition(
              properties: _words,
              child: SlideFit(
                largest: 2.2,
                alignment: Alignment.centerLeft,
                child: BalancedLines(child: Text(quote, style: tokens.display)),
              ),
            ),
          ),
          if (attribution != null) ...[
            SizedBox(height: spacing.lg),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: page.height * 0.16),
              child: Transition(
                properties: _attribution,
                child: SlideFit(
                  largest: 1.2,
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    attribution,
                    style: tokens.subtitle.copyWith(color: tokens.muted),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    if (image == null) return words;
    return Flex(
      direction: upright ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!upright) Expanded(child: words),
        SizedBox(
          width: upright ? null : page.width * _pictureShare,
          height: upright ? page.height * _pictureShare : null,
          child: Transition(
            properties: _picture,
            child: ClipRect(
              child: Image(image: image, fit: BoxFit.cover, semanticLabel: alt),
            ),
          ),
        ),
        if (upright) Expanded(child: words),
      ],
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* Reveal.staggered.play(ref, [
      if (image != null) (Entrance.block, [_picture]),
      (Entrance.pop, _marks),
      (Entrance.block, [_words]),
      if (attribution != null) (Entrance.item, [_attribution]),
    ]);
  }

  late final _marks = TransitionProperties.hiddenList(2, label: "$id mark");

  late final _words = TransitionProperties.hidden(debugLabel: "$id quote");

  late final _attribution = TransitionProperties.hidden(
    debugLabel: "$id attribution",
  );

  late final _picture = TransitionProperties.hidden(debugLabel: "$id picture");
}

/// One opening quotation mark: a dot with a tail that rises to the right.
class _QuotationMark extends CustomPainter {
  const _QuotationMark(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width / 2, size.height * 0.3);
    final dot = Offset(radius, size.height - radius);
    canvas.drawPath(
      Path()
        ..addOval(Rect.fromCircle(center: dot, radius: radius))
        ..moveTo(0, dot.dy)
        ..quadraticBezierTo(0, size.height * 0.12, size.width, 0)
        ..quadraticBezierTo(radius * 1.1, size.height * 0.3, dot.dx, dot.dy)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_QuotationMark old) => old.color != color;
}
