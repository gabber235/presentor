import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_banner/timeline.dart";

/// The second of the loop the banner shows.
final bannerTime = Signal.constant(0.0, debugLabel: "banner time");

/// The banner's size, in the deck's canvas units.
const bannerSize = Size(1280, 320);

/// The name the banner plays with.
const bannerName = "Presentor";

/// One tagline per theme, swapped word by word as the theme changes.
const taglines = [
  "Beautiful animated presentations, made by your AI coding agent.",
  "Things move from one slide to the next. Nothing cuts.",
  "A designed look in every theme, light and dark.",
];

/// The colours of the brand icon, the same in every theme: the banner's
/// themes change everything around it, never the icon itself.
abstract final class Brand {
  static const iconTop = Color(0xFF2442D4);
  static const iconBottom = Color(0xFF3E60FF);
  static const back = SlidePalette.grape;
  static const front = Color(0xFFF6F7FB);
  static const edge = Color(0xFF3050E8);
  static const tile = SlidePalette.mint;
  static const ball = SlidePalette.sun;
  static const ballLight = Color(0xFFFFCE5C);
  static const ballShade = Color(0xFFF29E12);
}

/// The colours of one theme of the banner, from a Presentor preset: the
/// paper, the name, the tagline, the glow behind the icon and the ring of
/// the wave that brings the theme in.
class BannerLook {
  const BannerLook({
    required this.paper,
    required this.name,
    required this.tagline,
    required this.glow,
    required this.ring,
  });

  /// A look from a [palette], with the name in [name].
  factory BannerLook.of(SlidePalette palette, {required Color name}) =>
      BannerLook(
        paper: palette.paper,
        name: name,
        tagline: palette.muted,
        glow: palette.shapes[0].withValues(alpha: palette.isDark ? 0.5 : 0.26),
        ring: palette.shapes[1],
      );

  final Color paper;
  final Color name;
  final Color tagline;
  final Color glow;
  final Color ring;

  /// The three looks the banner cycles through: sky, ocean and ember.
  static List<BannerLook> cycle(Brightness brightness) {
    final sky = SlideColors.sky.of(brightness);
    final ocean = SlideColors.ocean.of(brightness);
    final ember = SlideColors.ember.of(brightness);
    return [
      BannerLook.of(sky, name: sky.ink),
      BannerLook.of(ocean, name: ocean.accents[0]),
      BannerLook.of(
        ember,
        name: ember.accents[brightness == Brightness.dark ? 1 : 0],
      ),
    ];
  }
}

/// The colour of the page around the banner's rounded corners: GitHub's.
Color pageColor(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFF0D1117)
    : const Color(0xFFFFFFFF);

/// The type of one theme: the name's style, the tagline's, and how high the
/// name's glyphs reach.
class BannerType {
  const BannerType({
    required this.name,
    required this.tagline,
    required this.capHeight,
    required this.tops,
  });

  /// The name's style, before [measure] sizes it to the banner.
  final TextStyle name;

  /// The tagline's style, before [measure] fits it to the banner.
  final TextStyle tagline;

  /// The font's cap height, as a share of its size.
  final double capHeight;

  /// The top of each glyph of [bannerName], as a share of the font size
  /// above the baseline, measured from the font files at these weights.
  final List<double> tops;

  /// The three types, one per theme: IBM Plex Sans for sky, Fraunces for
  /// ocean and Unbounded for ember.
  static List<BannerType> cycle(BuildContext context) => [
    BannerType(
      name: context.slide.display.copyWith(
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation("wght", 700)],
        letterSpacing: -2,
      ),
      tagline: context.slide.body.copyWith(
        fontSize: 27,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      ),
      capHeight: 0.698,
      tops: const [
        0.698,
        0.525,
        0.537,
        0.537,
        0.537,
        0.537,
        0.667,
        0.537,
        0.525,
      ],
    ),
    // Fraunces at the display end of its optical sizes for the name, and
    // at its text size for the tagline.
    const BannerType(
      name: TextStyle(
        fontFamily: "Fraunces",
        package: "presentor_banner",
        fontWeight: FontWeight.w800,
        fontVariations: [
          FontVariation("wght", 800),
          FontVariation("opsz", 144),
        ],
        letterSpacing: -1,
      ),
      tagline: TextStyle(
        fontFamily: "Fraunces",
        package: "presentor_banner",
        fontSize: 29,
        fontWeight: FontWeight.w500,
        fontVariations: [FontVariation("wght", 500), FontVariation("opsz", 29)],
      ),
      capHeight: 0.7,
      tops: [0.7, 0.456, 0.456, 0.456, 0.456, 0.457, 0.557, 0.456, 0.456],
    ),
    const BannerType(
      name: TextStyle(
        fontFamily: "Unbounded",
        package: "presentor_banner",
        fontWeight: FontWeight.w700,
        fontVariations: [FontVariation("wght", 700)],
        letterSpacing: -3,
      ),
      tagline: TextStyle(
        fontFamily: "Unbounded",
        package: "presentor_banner",
        fontSize: 23,
        fontWeight: FontWeight.w400,
        fontVariations: [FontVariation("wght", 400)],
      ),
      capHeight: 0.75,
      tops: [0.75, 0.588, 0.588, 0.588, 0.588, 0.588, 0.725, 0.588, 0.588],
    ),
  ];
}

/// The name's cap height in every theme: IBM Plex Sans's at 124.
const nameCapHeight = 124 * 0.698;

/// How far the text keeps from the banner's right edge.
const textMargin = 64.0;

TextPainter _paint(String text, TextStyle style) => TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
)..layout();

/// [text] in [style], made smaller until it is at most [width] wide.
(TextPainter, TextStyle) _fit(String text, TextStyle style, double width) {
  final painter = _paint(text, style);
  if (painter.width <= width) return (painter, style);
  final scale = width / painter.width;
  final smaller = style.copyWith(
    fontSize: style.fontSize! * scale,
    letterSpacing: (style.letterSpacing ?? 0) * scale,
  );
  return (_paint(text, smaller), smaller);
}

/// [type]'s name at the banner's cap height.
TextStyle _nameAtSize(BannerType type) =>
    type.name.copyWith(fontSize: nameCapHeight / type.capHeight, height: 1);

/// [type]'s tagline at its line height.
TextStyle _lineAtSize(BannerType type) => type.tagline.copyWith(height: 1.2);

/// The styles of every theme's name and tagline, sized for the banner.
class BannerStyles {
  const BannerStyles(this.names, this.taglines);

  final List<TextStyle> names;
  final List<TextStyle> taglines;
}

/// Measures where the banner's parts rest, and the styles that fit it.
(BannerLayout, BannerStyles) measure(BuildContext context) {
  final types = BannerType.cycle(context);
  const iconSize = 176.0;
  const gap = 58.0;
  const lineGap = 20.0;

  // The first theme places everything: the icon and the text centred as a
  // group, the name's baseline and the tagline's.
  final skyName = _paint(bannerName, _nameAtSize(types[0]));
  final skyLine = _paint(taglines[0], _lineAtSize(types[0]));
  final skyWidth = math.max(skyName.width, skyLine.width);
  final left = (bannerSize.width - (iconSize + gap + skyWidth)) / 2;
  final textLeft = left + iconSize + gap;
  final textHeight = skyName.height + lineGap + skyLine.height;
  // A little below the middle, so the ball's hops over the name stay clear
  // of the top edge.
  final textTop = (bannerSize.height - textHeight) / 2 + 14;
  final nameBaseline = textTop + skyName.computeLineMetrics().first.baseline;
  final lineTop = textTop + skyName.height + lineGap;
  final lineBaseline = lineTop + skyLine.computeLineMetrics().first.baseline;

  // Every theme's name has the same cap height and every tagline its own
  // size, each made smaller if it would run past the right margin.
  final room = bannerSize.width - textMargin - textLeft;
  final letters = <List<Rect>>[];
  final landings = <List<double>>[];
  final words = <List<Rect>>[];
  final asides = <double>[];
  final names = <TextStyle>[];
  final lines = <TextStyle>[];
  var textWidth = 0.0;
  for (final (theme, type) in types.indexed) {
    final (name, nameStyle) = _fit(bannerName, _nameAtSize(type), room);
    final (line, lineStyle) = _fit(taglines[theme], _lineAtSize(type), room);
    names.add(nameStyle);
    lines.add(lineStyle);
    final nameOrigin = Offset(
      textLeft,
      nameBaseline - name.computeLineMetrics().first.baseline,
    );
    letters.add([
      for (var i = 0; i < bannerName.length; i++)
        name
            .getBoxesForSelection(
              TextSelection(baseOffset: i, extentOffset: i + 1),
            )
            .first
            .toRect()
            .shift(nameOrigin),
    ]);
    // A few pixels above each glyph, so the squashed ball sits on it.
    landings.add([
      for (final top in type.tops) nameBaseline - top * nameStyle.fontSize! - 4,
    ]);
    final lineOrigin = Offset(
      textLeft,
      lineBaseline - line.computeLineMetrics().first.baseline,
    );
    words.add([
      for (final match in RegExp(r"\S+").allMatches(taglines[theme]))
        line
            .getBoxesForSelection(
              TextSelection(baseOffset: match.start, extentOffset: match.end),
            )
            .map((box) => box.toRect())
            .reduce((a, b) => a.expandToInclude(b))
            .shift(lineOrigin),
    ]);
    final width = math.max(name.width, line.width);
    textWidth = math.max(textWidth, width);
    asides.add(bannerSize.width - textMargin - width * BannerLayout.asideScale);
  }
  final text = Rect.fromLTWH(textLeft, textTop, textWidth, textHeight);
  final layout = BannerLayout(
    size: bannerSize,
    icon: Rect.fromLTWH(
      left,
      text.center.dy - iconSize / 2,
      iconSize,
      iconSize,
    ),
    letters: letters,
    landings: landings,
    text: text,
    textAside: asides,
    words: words,
  );
  return (layout, BannerStyles(names, lines));
}

/// The banner at the time [bannerTime] holds.
class BannerView extends ConsumerWidget {
  const BannerView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      BannerPicture(time: ref.watch(bannerTime));
}

/// The banner at second [time] of its loop. With [castOnly] it draws only
/// what moves and the glow, on nothing and unclipped, so a test can see
/// whether any of it reaches the banner's edges.
class BannerPicture extends StatelessWidget {
  const BannerPicture({required this.time, this.castOnly = false, super.key});

  final double time;
  final bool castOnly;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final (layout, styles) = measure(context);
    final banner = _Banner(
      layout: layout,
      styles: styles,
      frame: frameAt(time, layout),
      looks: BannerLook.cycle(brightness),
      dark: brightness == Brightness.dark,
      castOnly: castOnly,
    );
    return SizedBox.fromSize(
      size: bannerSize,
      child: castOnly
          ? banner
          : ColoredBox(
              color: pageColor(brightness),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: banner,
              ),
            ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.layout,
    required this.styles,
    required this.frame,
    required this.looks,
    required this.dark,
    required this.castOnly,
  });

  final BannerLayout layout;
  final BannerStyles styles;
  final BannerFrame frame;
  final List<BannerLook> looks;
  final bool dark;
  final bool castOnly;

  BannerLook get from => looks[frame.from];
  BannerLook get to => looks[frame.to];

  @override
  Widget build(BuildContext context) {
    final changing = frame.from != frame.to;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The glow is drawn on its own too when only what could reach the
        // edges is drawn, so a test sees it if it does.
        if (castOnly) ...[
          Positioned.fill(
            child: _Glow(look: from, layout: layout),
          ),
          if (changing)
            Positioned.fill(
              child: _Glow(look: to, layout: layout),
            ),
        ],
        if (!castOnly) ...[
          Positioned.fill(
            child: _Backdrop(look: from, layout: layout),
          ),
          if (changing)
            Positioned.fill(
              child: ClipPath(
                clipper: _CircleClip(frame.waveCenter, frame.wave),
                child: _Backdrop(look: to, layout: layout),
              ),
            ),
          if (changing)
            Positioned.fill(
              child: CustomPaint(
                painter: _WavePainter(
                  center: frame.waveCenter,
                  radius: frame.wave,
                  end: frame.waveEnd,
                  kick: frame.kick,
                  color: to.ring,
                ),
              ),
            ),
        ],
        _text(),
        _icon(),
      ],
    );
  }

  Widget _text() {
    final text = layout.text;
    return Positioned.fromRect(
      rect: text,
      child: _Posed(
        pose: frame.text,
        alignment: Alignment.centerLeft,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < bannerName.length; i++)
              _placed(
                frame.boxes[i],
                text.topLeft,
                frame.letters[i],
                Text(
                  bannerName[i],
                  softWrap: false,
                  // The letter takes the new font and colour the moment the
                  // wave's edge reaches it, halfway through its flip.
                  style: styles.names[frame.faces[i]].copyWith(
                    color: looks[frame.faces[i]].name,
                  ),
                ),
              ),
            for (var line = 0; line < layout.words.length; line++)
              for (final (index, word) in RegExp(
                r"\S+",
              ).allMatches(taglines[line]).indexed)
                if (frame.lines[line][index].opacity > 0)
                  _placed(
                    layout.words[line][index],
                    text.topLeft,
                    frame.lines[line][index],
                    Text(
                      word.group(0)!,
                      softWrap: false,
                      style: styles.taglines[line].copyWith(
                        color: looks[line].tagline,
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _placed(Rect box, Offset origin, Stance pose, Widget child) {
    return Positioned(
      left: box.left - origin.dx,
      top: box.top - origin.dy,
      width: box.width + 40,
      height: box.height,
      child: _Posed(
        pose: pose,
        alignment: Alignment(-1 + box.width / (box.width + 40), 0),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );
  }

  Widget _icon() {
    final icon = layout.icon;
    final unit = layout.markUnit;
    Rect local(Rect rect) => rect.shift(-icon.topLeft);
    final ball = Rect.fromCircle(
      center: layout.ball,
      radius: layout.ballRadius,
    );
    // A soft, neutral shadow under each piece, so the icon reads on a light
    // paper as well as a dark one without tinting it.
    final shadow = [
      BoxShadow(
        color: const Color(0xFF0B1030).withValues(alpha: dark ? 0.45 : 0.16),
        blurRadius: 10 * unit,
        offset: Offset(0, 3 * unit),
      ),
    ];
    return Positioned.fromRect(
      rect: icon,
      child: _Posed(
        pose: frame.icon,
        alignment: Alignment.bottomCenter,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: _Posed(
                pose: frame.iconBack,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(icon.width * 0.225),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Brand.iconTop, Brand.iconBottom],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFF0B1030,
                        ).withValues(alpha: dark ? 0.55 : 0.18),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: local(layout.back),
              child: _Posed(
                pose: frame.back,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Brand.back,
                    borderRadius: BorderRadius.circular(11 * unit),
                    boxShadow: shadow,
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: local(layout.front),
              child: _Posed(
                pose: frame.front,
                child: _Window(
                  unit: unit,
                  ghosts: frame.ghosts,
                  shadow: shadow,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: local(layout.tile),
              child: _Posed(
                pose: const Stance(turn: -9 * math.pi / 180) + frame.tile,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Brand.tile,
                    borderRadius: BorderRadius.circular(5.5 * unit),
                    boxShadow: shadow,
                  ),
                ),
              ),
            ),
            for (final pose in frame.trail)
              if (pose.opacity > 0)
                Positioned.fromRect(
                  rect: local(ball),
                  child: _Posed(pose: pose, child: const _Ball(flat: true)),
                ),
            Positioned.fromRect(
              rect: local(ball),
              child: _Posed(pose: frame.ball, child: const _Ball()),
            ),
          ],
        ),
      ),
    );
  }
}

/// The amber ball, lit from its top left as in the app icon. A [flat] ball
/// is a copy in its trail: one light colour, so it never goes muddy when it
/// fades over a dark paper.
class _Ball extends StatelessWidget {
  const _Ball({this.flat = false});

  final bool flat;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: flat ? Brand.ballLight : null,
      gradient: flat
          ? null
          : const RadialGradient(
              center: Alignment(-0.35, -0.4),
              radius: 0.9,
              colors: [Brand.ballLight, Brand.ball, Brand.ballShade],
              stops: [0, 0.55, 1],
            ),
    ),
  );
}

/// The front card of the mark: a light window with a blue edge, the ball's
/// trail and the tile's shadow inside it.
class _Window extends StatelessWidget {
  const _Window({
    required this.unit,
    required this.ghosts,
    required this.shadow,
  });

  final double unit;
  final double ghosts;
  final List<BoxShadow> shadow;

  @override
  Widget build(BuildContext context) {
    // In the mark's units, relative to the card at (14, 27).
    Offset at(double x, double y) => Offset((x - 14) * unit, (y - 27) * unit);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Brand.front,
        borderRadius: BorderRadius.circular(11 * unit),
        border: Border.all(
          color: Brand.edge,
          width: 6.5 * unit,
          strokeAlign: BorderSide.strokeAlignCenter,
        ),
        boxShadow: shadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7.75 * unit),
        child: Stack(
          children: [
            // The tile's shadow, as the favicon draws it.
            Positioned.fromRect(
              rect: Rect.fromCenter(
                center: at(27, 63),
                width: 18 * unit,
                height: 18 * unit,
              ),
              child: Transform.rotate(
                angle: -20 * math.pi / 180,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Brand.tile.withValues(alpha: 0.34),
                    borderRadius: BorderRadius.circular(4.5 * unit),
                  ),
                ),
              ),
            ),
            for (final (x, y, r, alpha) in const [
              (59.0, 49.0, 10.0, 0.26),
              (69.0, 39.0, 13.0, 0.52),
            ])
              Positioned.fromRect(
                rect: Rect.fromCircle(center: at(x, y), radius: r * unit),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Brand.ball.withValues(alpha: alpha * ghosts),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// How far the glow behind the icon keeps from the banner's edges: it has
/// faded out completely this far inside them.
const glowMargin = 14.0;

/// The glow behind the icon: an oval as large as it can be while it fades
/// out before the nearest edges, a little wider than tall.
Rect glowOf(BannerLayout layout) {
  final center = layout.icon.center;
  final tall = math.min(center.dy, layout.size.height - center.dy) - glowMargin;
  final wide = math.min(
    math.min(center.dx, layout.size.width - center.dx) - glowMargin,
    tall * 1.4,
  );
  return Rect.fromCenter(center: center, width: 2 * wide, height: 2 * tall);
}

/// The paper of one theme with the glow behind the icon. It only depends on
/// the theme, so the loop's first and last frame show the same backdrop.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.look, required this.layout});

  final BannerLook look;
  final BannerLayout layout;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: look.paper,
    child: _Glow(look: look, layout: layout),
  );
}

/// The glow behind the icon alone, unclipped.
class _Glow extends StatelessWidget {
  const _Glow({required this.look, required this.layout});

  final BannerLook look;
  final BannerLayout layout;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: layout.size,
      painter: _GlowPainter(glowOf(layout), look.glow),
    );
  }
}

/// A soft oval glow, brightest behind the icon, that fades smoothly to
/// nothing at its edge, so it never shows a rim.
class _GlowPainter extends CustomPainter {
  _GlowPainter(this.oval, this.color);

  final Rect oval;
  final Color color;

  static const _steps = 12;

  @override
  void paint(Canvas canvas, Size size) {
    double fade(double s) => math.pow(1 - s * s, 2).toDouble();
    final stops = [for (var i = 0; i <= _steps; i++) i / _steps];
    final radius = oval.height / 2;
    final shader = RadialGradient(
      colors: [
        for (final s in stops) color.withValues(alpha: color.a * fade(s)),
      ],
      stops: stops,
    ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius));
    canvas
      ..save()
      ..translate(oval.center.dx, oval.center.dy)
      ..scale(oval.width / oval.height, 1)
      ..drawCircle(Offset.zero, radius, Paint()..shader = shader)
      ..restore();
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.oval != oval || old.color != color;
}

class _CircleClip extends CustomClipper<Path> {
  _CircleClip(this.center, this.radius);

  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_CircleClip old) =>
      old.center != center || old.radius != radius;
}

/// The edge of the wave: a bright ring with a softer echo behind it, and a
/// ring that pops out of the ball as it kicks.
class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.center,
    required this.radius,
    required this.end,
    required this.kick,
    required this.color,
  });

  final Offset center;
  final double radius;
  final double end;
  final double kick;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (kick > 0 && kick < 1) {
      canvas.drawCircle(
        center,
        20 + 60 * Curves.easeOut.transform(kick),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * (1 - kick)
          ..color = color.withValues(alpha: 0.8 * (1 - kick)),
      );
    }
    if (radius <= 0 || radius >= end) return;
    final fade = 1 - radius / end;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = color.withValues(alpha: 0.9 * fade),
    );
    if (radius > 36) {
      canvas.drawCircle(
        center,
        radius - 30,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = color.withValues(alpha: 0.35 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.radius != radius || old.kick != kick || old.color != color;
}

/// [child] in [pose], around [alignment].
class _Posed extends StatelessWidget {
  const _Posed({
    required this.pose,
    required this.child,
    this.alignment = Alignment.center,
  });

  final Stance pose;
  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (pose.opacity <= 0) return const SizedBox.shrink();
    final posed = pose.isRest(1e-9)
        ? child
        : Transform(
            transform: pose.matrix(),
            alignment: alignment,
            child: child,
          );
    return pose.opacity >= 1
        ? posed
        : Opacity(opacity: pose.opacity, child: posed);
  }
}
