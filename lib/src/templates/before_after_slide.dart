import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that sets what was against what it became: a card for
/// [before] and, after a click, a card for [after], in the deck's first colour, that wipes
/// open beside it.
///
/// Each card says what it is ([beforeLabel] and [afterLabel]) and shows
/// its text as large as fits below the heading. With [beforeImage] and
/// [afterImage] each card has its picture on top, with the text below it,
/// which is also what the picture says to who cannot see it. On an upright
/// page the cards stand under each other.
///
/// ```dart
/// BeforeAfterSlide(
///   id: "speed",
///   title: "Drawing a coast",
///   before: "Forty minutes by hand",
///   after: "Four seconds with tiles",
/// );
/// ```
class BeforeAfterSlide extends Slide {
  /// Creates a slide that sets [before] against [after].
  BeforeAfterSlide({
    required this.id,
    required this.title,
    required this.before,
    required this.after,
    this.beforeImage,
    this.afterImage,
    this.beforeLabel = "Before",
    this.afterLabel = "After",
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// How it was, in a few words.
  final String before;

  /// How it is now, in a few words.
  final String after;

  /// A picture of how it was, if any.
  final ImageProvider? beforeImage;

  /// A picture of how it is now, if any.
  final ImageProvider? afterImage;

  /// The name of the first card.
  final String beforeLabel;

  /// The name of the second card.
  final String afterLabel;

  @override
  String get label => title;

  @override
  String get heading => title;

  /// How long the second card takes to wipe open.
  static const wiping = Duration(milliseconds: 800);

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final color = tokens.shapes.first;
    return SlideFrame.titled(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.biggest;
          final upright = room.height > room.width;
          final gap = spacing.md;
          final card = upright
              ? Size(room.width, (room.height - gap) / 2)
              : Size((room.width - gap) / 2, room.height);
          final pad = spacing.lg;
          final base = DefaultTextStyle.of(context).style;
          final pictured = beforeImage != null || afterImage != null;
          final name = base
              .merge(tokens.heading)
              .readableOn(
                MediaQuery.sizeOf(context),
                share: ReadableTextStyle.leading,
              )
              .copyWith(height: 1.2);
          final named = name.fontSize! * 1.2 + pad;
          final body = base.merge(tokens.body);
          final text = body.fitting(
            [before, after],
            Size(
              card.width - pad * 2,
              card.height * (pictured ? 1 - _Side.pictureShare : 1) -
                  named -
                  pad * 2,
            ),
            largest: tokens.largestUnderHeading(body),
          );
          return Flex(
            direction: upright ? Axis.vertical : Axis.horizontal,
            spacing: gap,
            children: [
              Transition(
                properties: _before,
                child: _Side(
                  size: card,
                  name: beforeLabel,
                  nameStyle: name.copyWith(color: tokens.muted),
                  text: before,
                  textStyle: text,
                  image: beforeImage,
                  padding: pad,
                ),
              ),
              ConsumerBuilder(
                builder: (context, ref) {
                  final open = ref.watch(_open);
                  final start = upright
                      ? Alignment.topCenter
                      : Alignment.centerLeft;
                  return SizedBox.fromSize(
                    size: card,
                    child: Align(
                      alignment: start,
                      child: ClipRect(
                        child: Align(
                          alignment: start,
                          widthFactor: upright ? null : open,
                          heightFactor: upright ? open : null,
                          child: _Side(
                            size: card,
                            name: afterLabel,
                            nameStyle: name.copyWith(
                              color: tokens
                                  .textOn(color)
                                  .withValues(alpha: 0.8),
                            ),
                            fill: color,
                            text: after,
                            textStyle: text.copyWith(
                              color: tokens.textOn(color),
                            ),
                            image: afterImage,
                            padding: pad,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "before",
      (ref) => [
        runningHeading.play([_before].enter(Entrance.block)),
      ],
    ),
    ref.stage(
      "after",
      (ref) => [_open(1, wiping, from: 0, curve: Curves.easeInOutCubic)],
    ),
  ];

  late final _before = TransitionProperties.hidden(debugLabel: "$id before");

  late final _open = Signal.constant(0.0, debugLabel: "$id after");
}

/// One card of a [BeforeAfterSlide]: its picture, if any, then its name
/// and its text, on [fill] or on the colour of a card.
class _Side extends StatelessWidget {
  const _Side({
    required this.size,
    required this.name,
    required this.nameStyle,
    required this.text,
    required this.textStyle,
    required this.image,
    required this.padding,
    this.fill,
  });

  /// The share of the card a picture takes.
  static const pictureShare = 0.56;

  final Size size;
  final String name;
  final TextStyle nameStyle;
  final String text;
  final TextStyle textStyle;
  final ImageProvider? image;
  final double padding;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final image = this.image;
    return Container(
      width: size.width,
      height: size.height,
      decoration: tokens.card.copyWith(color: fill),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (image != null)
            SizedBox(
              height: size.height * pictureShare,
              child: Image(
                image: image,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(padding, padding, padding, 0),
            child: Text(name, style: nameStyle, maxLines: 1),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(padding),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(text, style: textStyle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
