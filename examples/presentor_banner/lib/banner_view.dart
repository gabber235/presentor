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

/// The colours of one theme of the banner, from a Presentor preset.
class BannerLook {
  const BannerLook({
    required this.paper,
    required this.name,
    required this.tagline,
    required this.icon,
    required this.iconTop,
    required this.back,
    required this.tile,
    required this.ball,
    required this.glow,
  });

  /// A look from a [palette], with the name in [name] and the back card in
  /// the palette's shape number [back].
  factory BannerLook.of(
    SlidePalette palette, {
    required Color name,
    required int back,
  }) {
    final dark = palette.isDark;
    final shapes = palette.shapes;
    return BannerLook(
      paper: palette.paper,
      name: name,
      tagline: palette.muted,
      icon: shapes[0],
      iconTop: Color.lerp(
        shapes[0],
        const Color(0xFFFFFFFF),
        dark ? 0.16 : 0.12,
      )!,
      back: shapes[back],
      tile: shapes[2],
      ball: shapes[1],
      glow: shapes[0].withValues(alpha: dark ? 0.22 : 0.1),
    );
  }

  factory BannerLook.between(BannerLook a, BannerLook b, double t) =>
      BannerLook(
        paper: Color.lerp(a.paper, b.paper, t)!,
        name: Color.lerp(a.name, b.name, t)!,
        tagline: Color.lerp(a.tagline, b.tagline, t)!,
        icon: Color.lerp(a.icon, b.icon, t)!,
        iconTop: Color.lerp(a.iconTop, b.iconTop, t)!,
        back: Color.lerp(a.back, b.back, t)!,
        tile: Color.lerp(a.tile, b.tile, t)!,
        ball: Color.lerp(a.ball, b.ball, t)!,
        glow: Color.lerp(a.glow, b.glow, t)!,
      );

  final Color paper;
  final Color name;
  final Color tagline;
  final Color icon;
  final Color iconTop;
  final Color back;
  final Color tile;
  final Color ball;
  final Color glow;

  /// The three looks the banner cycles through: sky, ocean and ember.
  static List<BannerLook> cycle(Brightness brightness) {
    final sky = SlideColors.sky.of(brightness);
    final ocean = SlideColors.ocean.of(brightness);
    final ember = SlideColors.ember.of(brightness);
    return [
      // The back card is grape in sky, indigo in ocean, raspberry in ember.
      BannerLook.of(sky, name: sky.ink, back: 3),
      BannerLook.of(ocean, name: ocean.accents[0], back: 4),
      BannerLook.of(
        ember,
        name: ember.accents[brightness == Brightness.dark ? 1 : 0],
        back: 3,
      ),
    ];
  }
}

/// The colour of the page around the banner's rounded corners: GitHub's.
Color pageColor(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFF0D1117)
    : const Color(0xFFFFFFFF);

/// Text styles of the banner, from the deck's theme.
TextStyle nameStyle(BuildContext context) => context.slide.display.copyWith(
  fontSize: 132,
  fontWeight: FontWeight.w700,
  height: 1,
  letterSpacing: -2,
);

TextStyle taglineStyle(BuildContext context) => context.slide.body.copyWith(
  fontSize: 27,
  fontWeight: FontWeight.w500,
  height: 1.2,
  letterSpacing: 0,
);

/// Measures where the banner's parts rest.
BannerLayout measure(BuildContext context) {
  final name = TextPainter(
    text: TextSpan(text: bannerName, style: nameStyle(context)),
    textDirection: TextDirection.ltr,
  )..layout();
  final lines = [
    for (final line in taglines)
      TextPainter(
        text: TextSpan(text: line, style: taglineStyle(context)),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];
  const iconSize = 184.0;
  const gap = 58.0;
  const lineGap = 22.0;
  final textWidth = [
    name.width,
    ...lines.map((line) => line.width),
  ].reduce(math.max);
  final groupWidth = iconSize + gap + textWidth;
  final left = (bannerSize.width - groupWidth) / 2;
  final icon = Rect.fromLTWH(
    left,
    (bannerSize.height - iconSize) / 2,
    iconSize,
    iconSize,
  );
  final textHeight = name.height + lineGap + lines.first.height;
  final text = Rect.fromLTWH(
    icon.right + gap,
    (bannerSize.height - textHeight) / 2 - 4,
    textWidth,
    textHeight,
  );
  final baseline = name.computeLineMetrics().first.baseline;
  final fontSize = nameStyle(context).fontSize!;
  final letters = <Rect>[];
  final landings = <double>[];
  for (var i = 0; i < bannerName.length; i++) {
    final box = name
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .first
        .toRect();
    letters.add(box.shift(text.topLeft));
    final glyph = switch (bannerName[i]) {
      "P" => 0.7,
      "t" => 0.62,
      _ => 0.52,
    };
    // A few pixels above the glyph, so the squashed ball sits on it.
    landings.add(text.top + baseline - glyph * fontSize - 4);
  }
  final top = text.top + name.height + lineGap;
  final words = [
    for (final (index, line) in lines.indexed)
      [
        for (final match in RegExp(r"\S+").allMatches(taglines[index]))
          line
              .getBoxesForSelection(
                TextSelection(baseOffset: match.start, extentOffset: match.end),
              )
              .map((box) => box.toRect())
              .reduce((a, b) => a.expandToInclude(b))
              .shift(Offset(text.left, top)),
      ],
  ];
  return BannerLayout(
    size: bannerSize,
    icon: icon,
    letters: letters,
    landings: landings,
    text: text,
    textAside: bannerSize.width - 64 - textWidth * BannerLayout.asideScale,
    words: words,
  );
}

/// The banner at the time [bannerTime] holds.
class BannerView extends ConsumerWidget {
  const BannerView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = Theme.of(context).brightness;
    final layout = measure(context);
    final frame = frameAt(ref.watch(bannerTime), layout);
    return SizedBox.fromSize(
      size: bannerSize,
      child: ColoredBox(
        color: pageColor(brightness),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: _Banner(
            layout: layout,
            frame: frame,
            looks: BannerLook.cycle(brightness),
            dark: brightness == Brightness.dark,
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.layout,
    required this.frame,
    required this.looks,
    required this.dark,
  });

  final BannerLayout layout;
  final BannerFrame frame;
  final List<BannerLook> looks;
  final bool dark;

  BannerLook get from => looks[frame.from];
  BannerLook get to => looks[frame.to];

  /// The look at [point], partway between the two themes as the wave passes.
  BannerLook lookAt(Offset point, {double band = 90}) =>
      BannerLook.between(from, to, frame.shift(point, band: band));

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: _Backdrop(look: from, layout: layout),
        ),
        if (frame.from != frame.to)
          Positioned.fill(
            child: ClipPath(
              clipper: _CircleClip(frame.waveCenter, frame.wave),
              child: _Backdrop(look: to, layout: layout),
            ),
          ),
        if (frame.from != frame.to)
          Positioned.fill(
            child: CustomPaint(
              painter: _WavePainter(
                center: frame.waveCenter,
                radius: frame.wave,
                end: frame.waveEnd,
                kick: frame.kick,
                color: to.ball,
              ),
            ),
          ),
        _text(context),
        _icon(),
      ],
    );
  }

  Widget _text(BuildContext context) {
    final text = layout.text;
    final name = nameStyle(context);
    final tagline = taglineStyle(context);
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
                layout.letters[i],
                text.topLeft,
                frame.letters[i],
                Text(
                  bannerName[i],
                  softWrap: false,
                  style: name.copyWith(
                    color: lookAt(
                      layout.letters[i].center,
                      band: flipBand * 0.02,
                    ).name,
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
                      style: tagline.copyWith(color: looks[line].tagline),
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
    final backLook = lookAt(layout.back.center);
    final frontLook = lookAt(layout.front.center);
    final tileLook = lookAt(layout.tile.center);
    final ballLook = lookAt(layout.ball);
    final iconLook = lookAt(icon.center);
    final ball = Rect.fromCircle(
      center: layout.ball,
      radius: layout.ballRadius,
    );
    Widget dot(Color color) => DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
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
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [iconLook.icon, iconLook.iconTop],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: iconLook.icon.withValues(
                          alpha: dark ? 0.35 : 0.28,
                        ),
                        blurRadius: 30,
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
                    color: backLook.back,
                    borderRadius: BorderRadius.circular(11 * unit),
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
                  frame: frameLookColor(frontLook),
                  ball: ballLook.ball,
                  ghosts: frame.ghosts,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: local(layout.tile),
              child: _Posed(
                pose: const Stance(turn: -9 * math.pi / 180) + frame.tile,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tileLook.tile,
                    borderRadius: BorderRadius.circular(5.5 * unit),
                  ),
                ),
              ),
            ),
            for (final pose in frame.trail)
              if (pose.opacity > 0)
                Positioned.fromRect(
                  rect: local(ball),
                  child: _Posed(pose: pose, child: dot(ballLook.ball)),
                ),
            Positioned.fromRect(
              rect: local(ball),
              child: _Posed(pose: frame.ball, child: dot(ballLook.ball)),
            ),
          ],
        ),
      ),
    );
  }

  /// The front card's edge takes the icon's colour, so the card reads as
  /// cut out of it.
  Color frameLookColor(BannerLook look) => look.icon;
}

/// The front card of the mark: a light window with the ball's trail inside.
class _Window extends StatelessWidget {
  const _Window({
    required this.unit,
    required this.frame,
    required this.ball,
    required this.ghosts,
  });

  final double unit;
  final Color frame;
  final Color ball;
  final double ghosts;

  @override
  Widget build(BuildContext context) {
    // In the mark's units, relative to the card at (14, 27).
    Rect at(double x, double y, double r) => Rect.fromCircle(
      center: Offset((x - 14) * unit, (y - 27) * unit),
      radius: r * unit,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7FB),
        borderRadius: BorderRadius.circular(11 * unit),
        border: Border.all(
          color: frame,
          width: 6.5 * unit,
          strokeAlign: BorderSide.strokeAlignCenter,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7.75 * unit),
        child: Stack(
          children: [
            for (final (x, y, r, alpha) in const [
              (59.0, 49.0, 10.0, 0.26),
              (69.0, 39.0, 13.0, 0.52),
            ])
              Positioned.fromRect(
                rect: at(x, y, r),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ball.withValues(alpha: alpha * ghosts),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The paper of one theme with a soft glow behind the icon.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.look, required this.layout});

  final BannerLook look;
  final BannerLayout layout;

  @override
  Widget build(BuildContext context) {
    final center = layout.icon.center;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: look.paper,
        gradient: RadialGradient(
          center: Alignment(
            center.dx / layout.size.width * 2 - 1,
            center.dy / layout.size.height * 2 - 1,
          ),
          radius: 1.6,
          colors: [
            look.glow,
            look.glow.withValues(alpha: 0),
            look.paper.withValues(alpha: 0),
          ],
          stops: const [0, 0.55, 1],
        ),
      ),
    );
  }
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
        20 + 70 * Curves.easeOut.transform(kick),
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
