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
        glow: palette.shapes[0].withValues(alpha: palette.isDark ? 0.24 : 0.12),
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

/// Text styles of the banner, from the deck's theme.
TextStyle nameStyle(BuildContext context) => context.slide.display.copyWith(
  fontSize: 124,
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
  const iconSize = 176.0;
  const gap = 58.0;
  const lineGap = 20.0;
  final textWidth = [
    name.width,
    ...lines.map((line) => line.width),
  ].reduce(math.max);
  final groupWidth = iconSize + gap + textWidth;
  final left = (bannerSize.width - groupWidth) / 2;
  final textHeight = name.height + lineGap + lines.first.height;
  // A little below the middle, so the ball's hops over the name stay clear
  // of the top edge.
  final text = Rect.fromLTWH(
    left + iconSize + gap,
    (bannerSize.height - textHeight) / 2 + 14,
    textWidth,
    textHeight,
  );
  final icon = Rect.fromLTWH(
    left,
    text.center.dy - iconSize / 2,
    iconSize,
    iconSize,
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
  Widget build(BuildContext context, WidgetRef ref) =>
      BannerPicture(time: ref.watch(bannerTime));
}

/// The banner at second [time] of its loop. With [castOnly] it draws only
/// what moves, on nothing and unclipped, so a test can see whether any of
/// it leaves the banner.
class BannerPicture extends StatelessWidget {
  const BannerPicture({required this.time, this.castOnly = false, super.key});

  final double time;
  final bool castOnly;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final layout = measure(context);
    final banner = _Banner(
      layout: layout,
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
    required this.frame,
    required this.looks,
    required this.dark,
    required this.castOnly,
  });

  final BannerLayout layout;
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
                  // The letter takes the new colour the moment the wave's
                  // edge reaches it, halfway through its flip.
                  style: name.copyWith(
                    color: frame.shift(layout.letters[i].center, band: 1) < 0.5
                        ? from.name
                        : to.name,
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

/// The paper of one theme with a soft glow behind the icon. It only depends
/// on the theme, so the same theme always paints the same pixels.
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
