import "dart:math";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "day.dart";
import "knee.dart";
import "small_circles.dart";
import "space.dart";
import "stage.dart";

/// What a dial tells.
enum Dial {
  horizon,
  speed,
  height,
  turn,

  /// Next to nothing is left of the fuel.
  leftFuel,
  rightFuel,
  finder,
}

/// The panel bends a little towards the pilot at both sides.
double panelAt(double x) => -.405 + .05 * pow(x / .5, 2);

/// The way the panel faces.
const panelOut = V3(0, -1, .06);

/// The dials of the panel: how far to the right, how high and what they tell.
const faces = [
  (-.27, .565, Dial.speed),
  (-.165, .565, Dial.height),
  (-.06, .565, Dial.turn),
  (-.27, .455, Dial.turn),
  (-.165, .455, Dial.horizon),
  (-.06, .455, Dial.speed),
  (.30, .575, Dial.leftFuel),
  (.30, .50, Dial.rightFuel),
];

double reachAt(double x) => x < .2 ? .043 : .029;

V3 faceAt(double x, double z) => V3(x, panelAt(x) - .004, z);

/// Where the direction finder stands and which way it faces.
const finder = V3(.150, -.480, .776);
const finderOut = V3(0, -.80, .60);
const finderUp = V3(0, .60, .80);

/// Its edge, which glows, lies under the ring.
const finderReach = .0508;

/// How far its dial lies behind the needle.
const finderDepth = .009;

/// The warm light behind the marks of a dial that shines [much], or the same
/// dial by day, with its lamp out.
Surface _lit(double much) => Surface(
  much == 0
      ? const Color(0xffffffff)
      : const Color.from(alpha: 1, red: 1, green: .854306, blue: .682),
  rough: .6,
  glow: much * 1.75,
);

Solid _face(String name, V3 at, V3 out, double reach, Dial dial) {
  final (x, y, z) = spot(at);
  Shape round(double much) => Shape.outline(
    Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: reach * 1000)),
    .4,
    surface: _lit(much),
  );
  final byNight = round(switch (dial) {
    Dial.finder => .07,
    Dial.horizon => .24,
    _ => .62,
  });
  final byDay = round(0);
  final here = Spot.facing(x, y, z, out: spot(out));
  return Solid(
    name,
    here.copyWith(x: plane.x + x, y: plane.y + y),
    (read) => read(moment).isDay ? byDay : byNight,
    space: around,
    page: (context) => CustomPaint(painter: _DialPaint(dial)),
  );
}

/// The face of the direction finder by day, when the sky shows in its glass.
/// It is painted behind the marks and the needle, which have to stay clear.
final finderByDay = () {
  final (x, y, z) = spot(finder - finderOut * (finderDepth - .0005));
  final here = Spot.facing(plane.x + x, plane.y + y, z, out: spot(finderOut));
  final face = Shape.outline(
    Path()..addOval(
      Rect.fromCircle(center: Offset.zero, radius: finderReach * 1000),
    ),
    .4,
    surface: _lit(0).copyWith(
      grain: const Grain(size: .3, depth: .04, patches: 9, uneven: .08),
    ),
  );
  return Solid(
    "finder by day",
    here,
    (read) => face,
    follows: since(onKneeFrom, here),
    space: around,
    page: (context) =>
        const CustomPaint(painter: _DialPaint(Dial.finder, mirrorsSky: true)),
  );
}();

/// The faces of all dials, each lit from behind.
final dials = [
  for (final (index, (x, z, dial)) in faces.indexed)
    _face("dial $index", faceAt(x, z), panelOut, reachAt(x), dial),
  _face(
    "finder",
    finder - finderOut * finderDepth,
    finderOut,
    finderReach,
    Dial.finder,
  ),
];

/// A dial nobody can read a number from: marks, a coloured arc, a hand.
class _DialPaint extends CustomPainter {
  const _DialPaint(this.dial, {this.mirrorsSky = false});

  final Dial dial;
  final bool mirrorsSky;

  @override
  bool shouldRepaint(_DialPaint old) =>
      old.dial != dial || old.mirrorsSky != mirrorsSky;

  static const _mark = Color(0xffd6d2c0);
  static const _hub = Color(0xff3c3e40);
  static const _side = 768.0;
  static const _middle = Offset(_side / 2, _side / 2);
  static const _r = _side * .485;

  /// The sky, down to the edge of the leather below the glass.
  void _sky(Canvas canvas) {
    const all = Rect.fromLTWH(0, 0, _side, _side);
    canvas
      ..drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff283040), Color(0xff38404e)],
          ).createShader(all),
      )
      ..drawPath(
        Path()
          ..moveTo(0, _side * .84)
          ..quadraticBezierTo(_side * .44, _side * .68, _side, _side * .83)
          ..lineTo(_side, _side)
          ..lineTo(0, _side)
          ..close(),
        Paint()..color = const Color(0xff33322d),
      );
  }

  static const _fine = Color(0xff656d79);

  /// The fine print of the maker, which only shows from close by.
  void _finePrint(Canvas canvas) {
    for (var i = 0; i < 180; i++) {
      if (i % 15 == 0) continue;
      final way = Offset.fromDirection(i * pi / 90, _r);
      canvas.drawLine(
        _middle + way * .535,
        _middle + way * (i % 5 == 0 ? .505 : .52),
        Paint()
          ..color = _fine
          ..strokeWidth = 1,
      );
    }
    for (final (text, high, size) in const [
      ("RELATIVE", .295, 8.4),
      ("BEARING", .325, 8.4),
      ("DEGREES", .362, 6.4),
    ]) {
      final words = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: ibmPlexSansFamily,
            fontWeight: FontWeight.w500,
            fontSize: size,
            letterSpacing: size * .2,
            color: _fine,
          ),
        ),
      )..layout();
      words
        ..paint(
          canvas,
          _middle + Offset(-words.width / 2, _r * high - words.height / 2),
        )
        ..dispose();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / _side, size.height / _side)
      ..drawColor(const Color(0xff17191c), BlendMode.src);
    if (mirrorsSky) _sky(canvas);
    void ray(
      double turn,
      double from,
      double to,
      double wide, [
      Color color = _mark,
    ]) {
      final way = Offset(sin(turn), -cos(turn)) * _r;
      canvas.drawLine(
        _middle + way * from,
        _middle + way * to,
        Paint()
          ..color = color
          ..strokeWidth = wide,
      );
    }

    void arc(double reach, double from, double to, Color color, double wide) =>
        canvas.drawArc(
          Rect.fromCircle(center: _middle, radius: reach - wide / 2),
          from * pi / 180,
          (to - from) * pi / 180,
          false,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = wide,
        );
    void hub(double reach) =>
        canvas.drawCircle(_middle, reach, Paint()..color = _hub);

    switch (dial) {
      case Dial.finder:
        for (var i = 0; i < 72; i++) {
          final big = i % 6 == 0;
          ray(i * pi / 36, .97, big ? .80 : .89, big ? 9 : 4);
        }
        canvas.drawPath(
          Path()..addPolygon(const [
            Offset(_side / 2 - 20, _side * .115),
            Offset(_side / 2 + 20, _side * .115),
            Offset(_side / 2, _side * .165),
          ], true),
          Paint()..color = const Color(0xffd66028),
        );
        canvas.drawLargeRing(
          _middle,
          _r * .56 - 2,
          Color(mirrorsSky ? 0xff747c88 : 0xff464a4e),
          4,
        );
        if (mirrorsSky) _finePrint(canvas);
      case Dial.leftFuel || Dial.rightFuel:
        for (var i = 0; i < 9; i++) {
          final big = i % 4 == 0;
          ray((-120 + 30 * i) * pi / 180, .92, big ? .70 : .80, big ? 15 : 8);
        }
        arc(_side * .445, 147, 164, const Color(0xffba3422), _side * .045);
        ray((dial == Dial.leftFuel ? -111 : -116) * pi / 180, -.20, .80, 15);
        hub(34);
      case Dial.horizon:
        final round = Rect.fromCircle(center: _middle, radius: _side / 2 - 8);
        canvas
          ..drawArc(
            round,
            pi,
            pi,
            true,
            Paint()..color = const Color(0xff5484a0),
          )
          ..drawArc(
            round,
            0,
            pi,
            true,
            Paint()..color = const Color(0xff5c422c),
          )
          ..drawLine(
            const Offset(8, _side / 2),
            const Offset(_side - 8, _side / 2),
            Paint()
              ..color = _mark
              ..strokeWidth = 5,
          )
          ..drawPath(
            Path()..addPolygon([
              for (final (x, y) in const [
                (-.5, 0),
                (-.15, 0),
                (0, .14),
                (.15, 0),
                (.5, 0),
              ])
                _middle + Offset(x * _r, y * _r),
            ], false),
            Paint()
              ..color = const Color(0xffec9632)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 8,
          );
      case Dial.speed || Dial.height || Dial.turn:
        if (dial == Dial.height) {
          arc(_side * .40, 150, 290, const Color(0xff468c54), _side * .045);
        }
        final (marks, long) = dial == Dial.turn ? (36, 3) : (60, 5);
        for (var i = 0; i < marks; i++) {
          final big = i % long == 0;
          ray(i / marks * 2 * pi, .93, big ? .78 : .86, big ? 6 : 3);
        }
        ray(
          switch (dial) {
            Dial.speed => 2.2,
            Dial.height => 3.9,
            _ => 1.1,
          },
          -.18,
          .74,
          9,
        );
        if (dial == Dial.speed) ray(5.1, -.1, .46, 12);
        hub(12);
    }
  }
}
