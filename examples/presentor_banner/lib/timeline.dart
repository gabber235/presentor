import "dart:math" as math;

import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";

// The banner as a pure function of time: where every part stands, how it is
// turned and squashed, and which theme it shows at any second of the loop.
// The slide only moves the time along; the view draws what this file says.

/// When each act of the loop plays, in seconds from its start.
abstract final class Acts {
  /// How long one loop takes; at this second the banner is where it starts.
  static const loop = 23.2;

  /// The ball hops across the name and back into the icon.
  static const run = (0.4, 5.0);

  /// The three theme changes; the last one goes back to the first theme.
  static const flips = [(5.2, 7.0), (12.7, 14.5), (20.95, 22.75)];

  /// The text moves aside and the mark's parts bloom in the room it leaves.
  static const breathe = (7.3, 12.5);

  /// The icon swallows the name and deals it back out.
  static const deal = (14.7, 20.8);

  /// Where each stage of the slide ends; each stage plays one part.
  static const stageEnds = [5.1, 7.15, 12.6, 14.6, 20.85, loop];
}

/// How far a part is moved, turned, squashed and faded from where it rests.
@immutable
class Stance {
  const Stance({
    this.dx = 0,
    this.dy = 0,
    this.turn = 0,
    this.sx = 1,
    this.sy = 1,
    this.flipX = 0,
    this.flipY = 0,
    this.opacity = 1,
  });

  /// [t] of the way from [a] to [b].
  factory Stance.between(Stance a, Stance b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return Stance(
      dx: l(a.dx, b.dx),
      dy: l(a.dy, b.dy),
      turn: l(a.turn, b.turn),
      sx: l(a.sx, b.sx),
      sy: l(a.sy, b.sy),
      flipX: l(a.flipX, b.flipX),
      flipY: l(a.flipY, b.flipY),
      opacity: l(a.opacity, b.opacity).clamp(0, 1),
    );
  }

  /// Where a part rests.
  static const rest = Stance();

  final double dx;
  final double dy;

  /// Turn in the picture plane, in radians.
  final double turn;
  final double sx;
  final double sy;

  /// Turn around the horizontal axis, like a card flipped over its top edge.
  final double flipX;

  /// Turn around the vertical axis, like a card spun on its side.
  final double flipY;
  final double opacity;

  /// Both poses at once: moves and turns add up, sizes and fades multiply.
  Stance operator +(Stance other) => Stance(
    dx: dx + other.dx,
    dy: dy + other.dy,
    turn: turn + other.turn,
    sx: sx * other.sx,
    sy: sy * other.sy,
    flipX: flipX + other.flipX,
    flipY: flipY + other.flipY,
    opacity: opacity * other.opacity,
  );

  /// Whether this pose is the rest pose, within [tolerance].
  bool isRest([double tolerance = 1e-6]) =>
      dx.abs() < tolerance &&
      dy.abs() < tolerance &&
      turn.abs() < tolerance &&
      (sx - 1).abs() < tolerance &&
      (sy - 1).abs() < tolerance &&
      flipX.abs() < tolerance &&
      flipY.abs() < tolerance &&
      (opacity - 1).abs() < tolerance;

  /// The pose as a transform around the part's centre, with a little depth
  /// so flips look like cards turning.
  Matrix4 matrix() => Matrix4.identity()
    ..setEntry(3, 2, 0.0011)
    ..translateByDouble(dx, dy, 0, 1)
    ..rotateZ(turn)
    ..rotateX(flipX)
    ..rotateY(flipY)
    ..scaleByDouble(sx, sy, 1, 1);

  @override
  bool operator ==(Object other) =>
      other is Stance &&
      other.dx == dx &&
      other.dy == dy &&
      other.turn == turn &&
      other.sx == sx &&
      other.sy == sy &&
      other.flipX == flipX &&
      other.flipY == flipY &&
      other.opacity == opacity;

  @override
  int get hashCode => Object.hash(dx, dy, turn, sx, sy, flipX, flipY, opacity);

  @override
  String toString() =>
      "Stance(dx: ${dx.toStringAsFixed(2)}, dy: ${dy.toStringAsFixed(2)}, "
      "turn: ${turn.toStringAsFixed(3)}, s: ${sx.toStringAsFixed(3)} x "
      "${sy.toStringAsFixed(3)}, flip: ${flipX.toStringAsFixed(3)} / "
      "${flipY.toStringAsFixed(3)}, opacity: ${opacity.toStringAsFixed(3)})";
}

/// A pose a part reaches [at], coming from the key before along [curve].
class Key {
  const Key(this.at, this.pose, [this.curve = Curves.easeInOutCubic]);

  final double at;
  final Stance pose;
  final Curve curve;
}

/// The pose at time [t] along [keys], which are sorted by time.
Stance track(double t, List<Key> keys) {
  if (t <= keys.first.at) return keys.first.pose;
  for (var i = 1; i < keys.length; i++) {
    final b = keys[i];
    if (t <= b.at) {
      final a = keys[i - 1];
      final span = b.at - a.at;
      final s = span <= 0 ? 1.0 : ((t - a.at) / span).clamp(0.0, 1.0);
      return Stance.between(a.pose, b.pose, b.curve.transform(s));
    }
  }
  return keys.last.pose;
}

/// 0 before [a], 1 after [b], and a smooth step between.
double smooth(double a, double b, double t) {
  final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// A bump that rises from 0 to 1 and back over [0, 1].
double bump(double s) => s <= 0 || s >= 1 ? 0 : math.sin(math.pi * s);

// The wave and the flips use these exact curves: Flutter's `Curves.easeIn`,
// `easeInOutCubic` and `easeOutBack` are cubic Béziers solved to within
// 0.001, so the wave would grow in small steps and a letter could cross its
// edge in one, swapping fonts several degrees before it is edge on.

/// Eases in and out, smoothly and without steps.
double inOutCubic(double x) {
  if (x < 0.5) return 4 * x * x * x;
  final y = -2 * x + 2;
  return 1 - y * y * y / 2;
}

/// Eases in, ending at exactly 1.
double inCubic(double x) => x * x * x;

/// Eases out past 1 and settles back, starting at exactly 0.
double backOut(double x) {
  const overshoot = 1.70158;
  final y = x - 1;
  return 1 + (overshoot + 1) * y * y * y + overshoot * y * y;
}

/// Degrees in radians.
double deg(double degrees) => degrees * math.pi / 180;

/// Where the banner's parts rest, measured once from the fonts and the size:
/// the frame works every pose out from these.
@immutable
class BannerLayout {
  const BannerLayout({
    required this.size,
    required this.icon,
    required this.letters,
    required this.landings,
    required this.text,
    required this.textAside,
    required this.words,
  });

  /// The banner's size.
  final Size size;

  /// The icon's square.
  final Rect icon;

  /// Each letter of the name in each theme's font, in banner coordinates:
  /// `letters[theme][letter]`.
  final List<List<Rect>> letters;

  /// The top of each letter's glyph in each theme's font, where the ball
  /// lands on it: `landings[theme][letter]`.
  final List<List<double>> landings;

  /// The name and the tagline together, wide enough for every theme's.
  final Rect text;

  /// Where [text]'s left edge stands in each theme while the parts take its
  /// room, at [asideScale] of its size.
  final List<double> textAside;

  /// The words of each tagline line, in banner coordinates; line `k` is
  /// theme `k`'s, in its font.
  final List<List<Rect>> words;

  static const asideScale = 0.8;

  /// A mark coordinate (the favicon's 100 by 100 view) inside the icon.
  Offset mark(double x, double y) =>
      icon.topLeft + Offset(markInset + x * markUnit, markInset + y * markUnit);

  /// The mark's units in the icon: the mark fills 80 percent of it.
  double get markUnit => icon.width * 0.8 / 100;
  double get markInset => icon.width * 0.1;

  Rect get back => Rect.fromPoints(mark(4, 13), mark(74, 67));
  Rect get front => Rect.fromPoints(mark(14, 27), mark(88, 85));
  Rect get tile => Rect.fromPoints(mark(28, 48), mark(50, 70));
  Offset get ball => mark(80, 29);
  double get ballRadius => 16.5 * markUnit;
}

/// Everything the view needs to draw one frame.
@immutable
class BannerFrame {
  const BannerFrame({
    required this.from,
    required this.to,
    required this.wave,
    required this.waveCenter,
    required this.waveEnd,
    required this.kick,
    required this.icon,
    required this.iconBack,
    required this.back,
    required this.front,
    required this.tile,
    required this.ball,
    required this.trail,
    required this.ghosts,
    required this.text,
    required this.letters,
    required this.boxes,
    required this.faces,
    required this.lines,
  });

  /// The theme the banner shows outside the wave, and the one inside it.
  final int from;
  final int to;

  /// How far the wave has grown from [waveCenter], 0 when there is none.
  final double wave;
  final Offset waveCenter;

  /// How far the wave grows before it covers everything.
  final double waveEnd;

  /// How far the kick that starts a wave has gone, 0 to 1, for its ring.
  final double kick;

  final Stance icon;

  /// The icon's square behind the mark.
  final Stance iconBack;
  final Stance back;
  final Stance front;
  final Stance tile;
  final Stance ball;

  /// The two copies of the ball that trail it while it runs.
  final List<Stance> trail;

  /// How much the mark's own trail behind the ball shows.
  final double ghosts;

  /// The name and tagline as one block.
  final Stance text;
  final List<Stance> letters;

  /// Where each letter of the name stands: in its theme's font at rest, and
  /// sliding from the old font's place to the new one's as a wave passes.
  final List<Rect> boxes;

  /// The theme whose font and colour each letter shows.
  final List<int> faces;

  /// The pose of every word of every tagline line; a hidden line is faded.
  final List<List<Stance>> lines;
}

/// How wide the edge of the wave is where a letter flips.
const flipBand = 170.0;

/// The banner at second [t] of the loop.
BannerFrame frameAt(double second, BannerLayout layout) {
  final t = second % Acts.loop;
  final n = layout.letters.first.length;

  // Theme changes: which theme shows, and how far the wave is.
  var done = 0;
  var inFlip = -1;
  for (final (index, (start, end)) in Acts.flips.indexed) {
    if (t >= end) done++;
    if (t >= start && t < end) inFlip = index;
  }
  const themes = 3;
  final from = inFlip >= 0 ? inFlip % themes : done % themes;
  final to = inFlip >= 0 ? (inFlip + 1) % themes : from;
  final center = layout.ball;
  final corners = [
    Offset.zero,
    Offset(layout.size.width, 0),
    Offset(0, layout.size.height),
    Offset(layout.size.width, layout.size.height),
  ];
  final waveEnd =
      corners.map((corner) => (corner - center).distance).reduce(math.max) +
      flipBand;
  var wave = 0.0;
  var kick = 0.0;
  var ball = Stance.rest;
  if (inFlip >= 0) {
    final s = t - Acts.flips[inFlip].$1;
    wave = waveEnd * inOutCubic(smooth(0.3, 1.55, s));
    kick = ((s - 0.3) / 0.5).clamp(0.0, 1.0);
    // The ball crouches, then pops and sends the wave out.
    ball = track(s, const [
      Key(0, Stance.rest),
      Key(0.28, Stance(dy: 5, sx: 1.12, sy: 0.82), Curves.easeIn),
      Key(0.36, Stance(dy: -3, sx: 1.22, sy: 1.22), Curves.easeOut),
      Key(0.75, Stance.rest, Curves.elasticOut),
    ]);
  }

  // The name and tagline: each letter flips into the new colour and font
  // as the wave's edge passes it, turning edge on at the moment it swaps.
  // The name stays set as one word: every letter takes the room it has in
  // the old font, growing or shrinking to its room in the new one while it
  // flips, and the letters after it move along, so swapped letters sit
  // together in the new font and the rest stay together in the old one.
  double edge(int i) =>
      (wave - (layout.letters[from][i].center - center).distance) / flipBand;
  final boxes = <Rect>[];
  if (inFlip < 0) {
    boxes.addAll(layout.letters[from]);
  } else {
    final old = layout.letters[from];
    final next = layout.letters[to];
    double mix(double a, double b, double f) => a + (b - a) * f;
    var x = 0.0;
    for (var i = 0; i < n; i++) {
      final f = inOutCubic((edge(i) + 0.5).clamp(0.0, 1.0));
      if (i == 0) x = mix(old[0].left, next[0].left, f);
      boxes.add(
        Rect.fromLTWH(
          x,
          mix(old[i].top, next[i].top, f),
          mix(old[i].width, next[i].width, f),
          mix(old[i].height, next[i].height, f),
        ),
      );
      if (i < n - 1) {
        x += mix(
          old[i + 1].left - old[i].left,
          next[i + 1].left - next[i].left,
          f,
        );
      }
    }
  }

  int face(int i) => inFlip >= 0 && edge(i) >= 0 ? to : from;
  final faces = List<int>.generate(n, face);
  final letters = List<Stance>.generate(n, (i) {
    if (inFlip < 0) return Stance.rest;
    final u = edge(i);
    if (u <= -0.5 || u >= 0.5) return Stance.rest;
    if (u < 0) {
      final f = inCubic((u + 0.5) / 0.5);
      return Stance(flipX: deg(90) * f, dy: -6 * f);
    }
    final f = backOut(u / 0.5);
    return Stance(flipX: -deg(90) * (1 - f), dy: -6 * (1 - f));
  });

  // Tagline: the old line's words flip away and the new line's flip in
  // with the wave; outside a change only the current line shows.
  final lines = [
    for (var line = 0; line < layout.words.length; line++)
      [
        for (final word in layout.words[line])
          _word(line, word, from, to, inFlip >= 0, wave, center),
      ],
  ];

  var icon = Stance.rest;
  var iconBack = Stance.rest;
  var back = Stance.rest;
  var front = Stance.rest;
  var tile = Stance.rest;
  var text = Stance.rest;
  var ghosts = 1.0;
  var trail = const [Stance(opacity: 0), Stance(opacity: 0)];

  // Act one: the ball runs the name.
  final (runStart, runEnd) = Acts.run;
  if (t >= runStart && t < runEnd) {
    final run = _Run(layout, from);
    final s = t - runStart;
    ball = ball + run.ball(s);
    trail = [
      run.ball(s - 0.05) + Stance(opacity: 0.42 * run.trail(s)),
      run.ball(s - 0.1) + Stance(opacity: 0.2 * run.trail(s)),
    ];
    for (var i = 0; i < n; i++) {
      letters[i] = letters[i] + run.dip(i, s);
    }
    icon = icon + run.icon(s);
    ghosts = 1 - run.trail(s);
  }

  // Act two: the text moves aside and the mark breathes out into its room.
  final (breatheStart, breatheEnd) = Acts.breathe;
  if (t >= breatheStart && t < breatheEnd) {
    final s = (t - breatheStart) / (breatheEnd - breatheStart);
    final room = _Room(layout, from);
    text = track(s, [
      const Key(0, Stance.rest),
      Key(0.17, room.aside, Curves.easeInOutCubic),
      Key(0.83, room.aside),
      const Key(1, Stance.rest, Curves.easeInOutCubic),
    ]);
    back = room.part(
      s,
      layout.back.center,
      0.2,
      -0.04,
      -14,
      1.7,
      0.72,
      0.16,
      -40,
      1.3,
    );
    front = room.part(
      s,
      layout.front.center,
      0.58,
      0.05,
      10,
      1.65,
      0.3,
      -0.08,
      30,
      1.3,
    );
    tile = room.part(
      s,
      layout.tile.center,
      0.4,
      0.22,
      220,
      2.4,
      0.12,
      -0.3,
      400,
      1.8,
    );
    ball =
        ball +
        room.part(s, layout.ball, 0.86, -0.18, 0, 2.2, 0.5, 0.26, 0, 1.5);
    iconBack = track(s, const [
      Key(0, Stance.rest),
      Key(0.2, Stance(sx: 0.84, sy: 0.84, opacity: 0.5)),
      Key(0.84, Stance(sx: 0.84, sy: 0.84, opacity: 0.5)),
      Key(1, Stance.rest),
    ]);
    ghosts = 1 - smooth(0.02, 0.12, s) + smooth(0.88, 0.98, s);
    // Letters and words float while they stand aside.
    final float = smooth(0.16, 0.3, s) * (1 - smooth(0.72, 0.86, s));
    final seconds = t - breatheStart;
    for (var i = 0; i < n; i++) {
      final wave = math.sin(2 * math.pi * 0.55 * seconds + i * 0.7) * float;
      letters[i] = letters[i] + Stance(dy: 7 * wave, turn: deg(3) * wave);
    }
    for (final (index, word) in lines[1].indexed) {
      final wave =
          math.sin(2 * math.pi * 0.55 * seconds + index * 0.9 + 1) * float;
      lines[1][index] = word + Stance(dy: 4 * wave, turn: deg(2) * wave);
    }
  }

  // Act three: the icon swallows the name and deals it back out.
  final (dealStart, dealEnd) = Acts.deal;
  if (t >= dealStart && t < dealEnd) {
    final deal = _Deal(layout, from);
    final s = t - dealStart;
    icon = icon + deal.icon(s);
    front = front + deal.hand(s);
    ball = ball + deal.head(s);
    for (var i = 0; i < n; i++) {
      letters[i] = letters[i] + deal.letter(i, s);
    }
  }

  return BannerFrame(
    from: from,
    to: to,
    wave: wave,
    waveCenter: center,
    waveEnd: waveEnd,
    kick: kick,
    icon: icon,
    iconBack: iconBack,
    back: back,
    front: front,
    tile: tile,
    ball: ball,
    trail: trail,
    ghosts: ghosts.clamp(0, 1),
    text: text,
    letters: letters,
    boxes: boxes,
    faces: faces,
    lines: lines,
  );
}

/// One tagline word: the line of the theme that shows, flipping out or in
/// as the wave's edge passes it during a change.
Stance _word(
  int line,
  Rect word,
  int from,
  int to,
  bool changing,
  double wave,
  Offset center,
) {
  if (!changing) return line == from ? Stance.rest : const Stance(opacity: 0);
  if (line != from && line != to) return const Stance(opacity: 0);
  final u = (wave - (word.center - center).distance) / flipBand;
  if (line == from) {
    if (u <= -0.5) return Stance.rest;
    if (u >= 0) return const Stance(opacity: 0);
    final f = inCubic((u + 0.5) / 0.5);
    return Stance(flipX: deg(90) * f, dy: -8 * f, opacity: 1 - f * f);
  }
  if (u <= 0) return const Stance(opacity: 0);
  if (u >= 0.5) return Stance.rest;
  final f = backOut(u / 0.5);
  return Stance(
    flipX: -deg(90) * (1 - f),
    dy: 10 * (1 - f),
    opacity: (u / 0.2).clamp(0, 1),
  );
}

/// The ball's run across the name, in seconds from the start of the act.
class _Run {
  _Run(this.layout, int theme)
    : r = layout.ballRadius,
      letters = layout.letters[theme],
      landings = layout.landings[theme];

  final BannerLayout layout;
  final double r;

  /// The name and its glyph tops in the font of the theme the run plays in.
  final List<Rect> letters;
  final List<double> landings;

  static const length = 4.6;
  static const firstLanding = 0.64;
  static const hop = 0.345;
  int get count => letters.length;
  double landing(int i) => firstLanding + i * hop;
  double get lastLanding => landing(count - 1);
  double get home => lastLanding + 1.0;

  /// Where the ball stands on letter [i], from where it rests.
  Offset spot(int i) => Offset(
    letters[i].center.dx - layout.ball.dx,
    landings[i] - r - layout.ball.dy,
  );

  Stance ball(double s) {
    if (s <= 0 || s >= length) return Stance.rest;
    // Crouch before the jump.
    if (s < 0.24) {
      final f = Curves.easeInOut.transform(s / 0.24);
      return Stance(dy: 0.25 * r * f, sx: 1 + 0.08 * f, sy: 1 - 0.14 * f);
    }
    for (var i = 0; i < count; i++) {
      final end = landing(i);
      final start = i == 0 ? 0.24 : landing(i - 1);
      if (s < end) {
        final a = i == 0 ? Offset(0, 0.25 * r) : spot(i - 1);
        final b = spot(i);
        final f = (s - start) / (end - start);
        final height = i == 0 ? 40.0 : 30.0;
        final stretch = 1 + 0.1 * bump(f);
        return Stance(
              dx: a.dx + (b.dx - a.dx) * f,
              dy: a.dy + (b.dy - a.dy) * f - height * 4 * f * (1 - f),
              sx: 1 / stretch,
              sy: stretch,
            ) +
            _squash(s - (i == 0 ? 0.24 : landing(i - 1)), i == 0 ? 0 : 1);
      }
    }
    if (s < home) {
      // Back over the name, just clear of its tallest letter, and only down
      // into the icon once it has passed the name: low enough to stay inside
      // the banner, high enough to touch no letter.
      final a = spot(count - 1);
      final cruise = spot(0).dy - 10;
      final f = (s - lastLanding) / (home - lastLanding);
      final along = (1 - math.cos(math.pi * f)) / 2;
      final y = f < 0.3
          ? a.dy + (cruise - a.dy) * Curves.easeOut.transform(f / 0.3)
          : f < 0.8
          ? cruise
          : cruise * (1 - Curves.easeIn.transform((f - 0.8) / 0.2));
      final stretch = 1 + 0.12 * bump(f);
      return Stance(
            dx: a.dx * (1 - along),
            dy: y,
            sx: 1 / stretch,
            sy: stretch,
          ) +
          _squash(s - lastLanding, 1);
    }
    // Lands in the icon and settles.
    return _squash(s - home, 1.3);
  }

  /// The squash of a landing [since] seconds ago, at [strength].
  Stance _squash(double since, double strength) {
    if (since < 0 || since > 0.3 || strength == 0) return Stance.rest;
    final f = math.exp(-since * 14) * math.cos(since * 26) * strength;
    return Stance(
      sx: 1 + 0.14 * f,
      sy: 1 - 0.18 * f,
      dy: 0.18 * r * f.clamp(0, 1),
    );
  }

  /// How much the trail behind the ball shows.
  double trail(double s) =>
      smooth(0.2, 0.4, s) * (1 - smooth(home - 0.15, home, s));

  /// Letter [i] dips where the ball lands on it, and springs back.
  Stance dip(int i, double s) {
    final since = s - landing(i);
    if (since < 0 || since > 0.9) return Stance.rest;
    final press = since < 0.05
        ? since / 0.05
        : math.exp(-(since - 0.05) * 7) * math.cos((since - 0.05) * 15);
    return Stance(dy: 12 * press, sy: 1 - 0.12 * press.clamp(0, 1));
  }

  /// The icon gives as the ball leaves and when it comes home.
  Stance icon(double s) {
    final leave = s < 0.5 ? bump(((s - 0.12) / 0.3).clamp(0, 1)) : 0.0;
    final back = s > home && s < home + 0.5
        ? math.exp(-(s - home) * 9) * math.sin((s - home) * 22)
        : 0.0;
    return Stance(
      sx: 1 + 0.04 * leave + 0.05 * back,
      sy: 1 - 0.05 * leave - 0.06 * back,
    );
  }
}

/// Where the text goes while the parts take its room, and the parts' paths.
class _Room {
  _Room(this.layout, int theme) : textAside = layout.textAside[theme];

  final BannerLayout layout;

  /// Where the text stands aside in the theme the act plays in.
  final double textAside;

  Stance get aside => Stance(
    dx: textAside - layout.text.left,
    sx: BannerLayout.asideScale,
    sy: BannerLayout.asideScale,
  );

  /// The room the parts may use: left of where the text stands aside.
  Rect get room =>
      Rect.fromLTRB(40, 40, textAside - 60, layout.size.height - 40);

  /// A part resting at [home] blooms out to ([x], [y]) of the room, turned
  /// [turn] degrees at [scale], swirls through ([x2], [y2]), and comes home.
  Stance part(
    double s,
    Offset home,
    double x,
    double y,
    double turn,
    double scale,
    double x2,
    double y2,
    double turn2,
    double scale2,
  ) {
    Stance at(double fx, double fy, double turn, double scale) {
      final point = Offset(
        room.left + room.width * fx,
        room.center.dy + room.height * fy,
      );
      return Stance(
        dx: point.dx - home.dx,
        dy: point.dy - home.dy,
        turn: deg(turn),
        sx: scale,
        sy: scale,
      );
    }

    const e = Cubic(0.55, 0, 0.25, 1);
    return track(s, [
      const Key(0.12, Stance.rest),
      Key(0.4, at(x, y, turn, scale), e),
      Key(0.68, at(x2, y2, turn2, scale2), e),
      const Key(0.95, Stance.rest, e),
    ]);
  }
}

/// The icon as a dealer, in seconds from the start of the act.
class _Deal {
  _Deal(this.layout, int theme) : letters = layout.letters[theme];

  final BannerLayout layout;

  /// The name in the font of the theme the deal plays in: it takes the
  /// letters from there and deals them back there.
  final List<Rect> letters;

  int get count => letters.length;
  double takeStart(int i) => 0.5 + i * 0.12;
  static const take = 0.42;
  double gulp(int i) => takeStart(i) + take;
  double get lastGulp => gulp(count - 1);
  double get firstThrow => lastGulp + 1.1;
  static const throwGap = 0.18;

  /// When letter [i] is thrown: the last letter first, so a letter in the
  /// air never crosses one that has landed.
  double throwAt(int i) => firstThrow + (count - 1 - i) * throwGap;
  double get lastThrow => firstThrow + (count - 1) * throwGap;
  static const flight = 0.38;
  double get bow => lastThrow + flight + 0.1;

  /// Where the letters go in: the middle of the front card.
  Offset get mouth => layout.front.center;

  Stance icon(double s) {
    final base = track(s, [
      const Key(0, Stance.rest),
      const Key(
        0.3,
        Stance(dx: -6, turn: -0.09, sx: 0.97, sy: 1.03),
        Curves.easeOut,
      ),
      const Key(
        0.55,
        Stance(dx: 10, dy: 3, turn: 0.14, sx: 1.05, sy: 0.97),
        Cubic(0.3, 1.4, 0.5, 1),
      ),
      Key(
        lastGulp + 0.05,
        const Stance(dx: 10, dy: 3, turn: 0.14, sx: 1.05, sy: 0.97),
      ),
      // Full: it puffs up and chews.
      Key(lastGulp + 0.35, const Stance(dy: -4, sx: 1.14, sy: 1.1)),
      Key(lastGulp + 0.5, const Stance(dy: -2, sx: 1.08, sy: 1.16)),
      Key(lastGulp + 0.65, const Stance(dy: -4, sx: 1.16, sy: 1.06)),
      Key(lastGulp + 0.8, const Stance(dy: -3, sx: 1.12, sy: 1.1)),
      // Winds up and holds a beat before the first throw.
      Key(
        firstThrow - 0.3,
        const Stance(dx: -9, turn: -0.16, sx: 1.06, sy: 1.08),
        Curves.easeOut,
      ),
      Key(
        firstThrow - 0.1,
        const Stance(dx: -10, turn: -0.17, sx: 1.06, sy: 1.08),
      ),
      Key(firstThrow + 0.05, const Stance(dx: 4, turn: 0.04)),
      Key(lastThrow + 0.1, const Stance(dx: 4, turn: 0.04)),
      // A small bow, then up again.
      Key(
        bow,
        const Stance(dy: 10, turn: 0.1, sx: 1.05, sy: 0.86),
        Curves.easeInOut,
      ),
      Key(bow + 0.25, const Stance(dy: 10, turn: 0.1, sx: 1.05, sy: 0.86)),
      Key(bow + 0.55, const Stance(dy: -4, sx: 0.98, sy: 1.04), Curves.easeOut),
      Key(bow + 0.85, Stance.rest, Curves.easeInOut),
    ]);
    var pulse = Stance.rest;
    for (var i = 0; i < count; i++) {
      final g = s - gulp(i);
      if (g >= 0 && g < 0.16) {
        final f = bump(g / 0.16);
        pulse = pulse + Stance(sx: 1 + 0.1 * f, sy: 1 - 0.11 * f);
      }
      final w = s - throwAt(i);
      if (w >= -0.09 && w < 0) {
        final f = Curves.easeIn.transform((w + 0.09) / 0.09);
        pulse = pulse + Stance(dx: -5 * f, turn: -0.1 * f);
      } else if (w >= 0 && w < 0.16) {
        final f = 1 - Curves.easeOut.transform(w / 0.16);
        pulse =
            pulse +
            Stance(
              dx: 9 * f,
              turn: 0.17 * f,
              sx: 1 + 0.06 * f,
              sy: 1 - 0.05 * f,
            );
      }
    }
    return base + pulse;
  }

  /// The front card is its hand: it flicks with every throw.
  Stance hand(double s) {
    var pose = Stance.rest;
    for (var i = 0; i < count; i++) {
      final w = s - throwAt(i);
      if (w < -0.1 || w > 0.16) continue;
      pose =
          pose +
          track(w, const [
            Key(-0.1, Stance.rest),
            Key(-0.02, Stance(dx: -4, turn: -0.21), Curves.easeOut),
            Key(0.03, Stance(dx: 5, turn: 0.28), Curves.easeIn),
            Key(0.16, Stance.rest, Curves.easeOut),
          ]);
    }
    return pose;
  }

  /// The ball is its head: it watches the letters come in, nods as it
  /// swallows, bobs with every throw, bows, and hops when it is done.
  Stance head(double s) {
    final look = track(s, [
      const Key(0.3, Stance.rest),
      const Key(0.6, Stance(dx: 12, dy: 8)),
      Key(lastGulp + 0.1, const Stance(dx: 12, dy: 8)),
      Key(lastGulp + 0.35, const Stance(dy: -9, sx: 1.1, sy: 1.1)),
      Key(firstThrow - 0.3, const Stance(dx: -9, dy: -4), Curves.easeOut),
      Key(firstThrow - 0.1, const Stance(dx: -9, dy: -4)),
      Key(firstThrow + 0.05, const Stance(dx: 6, dy: -3)),
      Key(lastThrow + 0.1, const Stance(dx: 6, dy: -3)),
      Key(bow, const Stance(dx: 4, dy: 12), Curves.easeInOut),
      Key(bow + 0.25, const Stance(dx: 4, dy: 12)),
      Key(bow + 0.45, Stance.rest),
      // The happy hop.
      Key(bow + 0.7, const Stance(dy: -30, sx: 0.94, sy: 1.08), Curves.easeOut),
      Key(bow + 0.9, const Stance(dy: 2, sx: 1.14, sy: 0.84), Curves.easeIn),
      Key(bow + 1.15, Stance.rest, Curves.easeOut),
    ]);
    var nod = Stance.rest;
    for (var i = 0; i < count; i++) {
      final g = s - gulp(i);
      if (g >= 0 && g < 0.16) nod = nod + Stance(dy: 6 * bump(g / 0.16));
      final w = s - throwAt(i);
      if (w >= 0 && w < 0.18) nod = nod + Stance(dy: -10 * bump(w / 0.18));
    }
    return look + nod;
  }

  /// Letter [i] flies into the card, then is dealt back to its place.
  Stance letter(int i, double s) {
    final home = letters[i].center;
    final into = mouth - home;
    final start = takeStart(i);
    if (s < start) return Stance.rest;
    if (s < gulp(i)) {
      final f = const Cubic(0.6, 0, 0.3, 1).transform((s - start) / take);
      return Stance(
        dx: into.dx * f,
        dy: into.dy * f - 40 * 4 * f * (1 - f),
        sx: 1 - 0.88 * f,
        sy: 1 - 0.88 * f,
        turn: -deg(30) * f,
        opacity: 1 - smooth(0.75, 1, f),
      );
    }
    final out = throwAt(i);
    if (s < out) return const Stance(opacity: 0);
    final w = s - out;
    if (w < flight) {
      final f = (w / flight).clamp(0.0, 1.0);
      final x = Curves.easeOut.transform(f);
      final grow = Curves.easeOutBack.transform(f);
      return Stance(
        dx: into.dx * (1 - x),
        dy: into.dy * (1 - x) - 55 * 4 * x * (1 - x),
        sx: 0.12 + 0.88 * grow,
        sy: 0.12 + 0.88 * grow,
        flipY: 2 * math.pi * (1 - Curves.easeOutCubic.transform(f)),
        opacity: smooth(0, 0.12, f),
      );
    }
    // Lands and settles.
    final since = w - flight;
    if (since > 0.4) return Stance.rest;
    final f = math.exp(-since * 12) * math.cos(since * 24);
    return Stance(sx: 1 + 0.08 * f, sy: 1 - 0.12 * f, dy: 4 * f.clamp(0, 1));
  }
}
