part of "fold_in_half.dart";

const _stocks = [
  _yellow,
  _red,
  _blue,
  _white,
  _green,
  Color(0xfffa9dc1),
  Color(0xffff8b21),
  _ink,
  _sky,
];
const _letters = [_ink, _ink, _white, _ink, _white, _ink, _ink, _white, _ink];

final _test = Signal.constant(0.0, debugLabel: "quarter turn");
final _ratio = Signal.constant(sqrt2, debugLabel: "long edge");
final _number = Signal.constant(1.0, debugLabel: "halves");

Iterable<Script> _testLength(AnimationRef ref) sync* {
  yield ref.stage("length", (ref) sync* {
    ref.say(
      "A little over one point four times as long as it is wide. Change that length and the edges miss.",
    );
    yield _test(1, 1450.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("a3", (ref) sync* {
    ref.say("Get it right and you can do it again. A two. A three.");
    yield _ratio(sqrt2, 250.ms, curve: Curves.easeOut);
    yield _number(2, 980.ms, curve: Curves.easeInOut);
    yield _number(3, 980.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("a4", (ref) sync* {
    ref.say("And here's the one in our printer.");
    yield _number(4, 1140.ms, curve: Curves.easeInOut);
  });
}

extension _Measure on _Table {
  double get width => tall ? min(h * .32, 690) : min(490, w * .332);
  Offset get base => tall ? at(.5, .873) : at(.31, .9);
  Rect parent(double ratio) =>
      base.translate(0, -width * ratio / 2).sheet(width, ratio);

  void compare(Canvas c, double test, double x, double swing) {
    final turn = test.between(.09, .63);
    final stand = test.between(.63, 1);
    if (turn == 0) {
      diagonal(c, _mix(swing, 1, test.between(0, .09)));
      return;
    }
    final original = Rect.fromLTWH(pin.dx, pin.dy - unit, unit * sqrt2, unit);
    final end = parent(x);
    final guide = Rect.lerp(
      original,
      end.center.sheet(width * x, 1 / x),
      stand,
    )!;
    c.around(guide.center, stand * pi / 2, () {
      c.save();
      c.translate(guide.center.dx, guide.center.dy);
      c.scale(1 - .16 * sin(stand * pi));
      c.translate(-guide.center.dx, -guide.center.dy);
      if (stand > 0) {
        c.block(guide, _yellow.withValues(alpha: stand));
        c.block(
          Rect.fromLTWH(guide.left, guide.top, guide.height, guide.height),
          _blue.withValues(alpha: stand),
        );
      }
      c.outline(guide);
      c.restore();
    });
    if (turn < 1) {
      final r = original.center.sheet(unit);
      c.around(r.center, -pi / 2, () {
        c.hinge(
          r,
          turn,
          front: () {
            c.around(r.center, pi / 2, () {
              c.block(original, _yellow);
              c.block(
                original.bottomLeft.translate(0, -unit) & Size.square(unit),
                _blue,
              );
            });
          },
          back: (r) => c.block(r, _red),
        );
      });
    } else {
      final r = Rect.lerp(
        Rect.fromLTWH(original.left, original.top, unit / sqrt2, unit),
        parent(x.foldedRatio),
        stand,
      )!;
      c.block(r, _red.withValues(alpha: 1 - .13 * stand));
      c.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = _ink,
      );
      c.outline(end.inflate(8), weight: 4);
      final a = parent(sqrt2).topRight;
      final knob = end.topRight;
      c.drawLine(
        a.translate(-36, 0),
        a.translate(80, 0),
        Paint()
          ..color = _ink
          ..strokeWidth = 6,
      );
      c.drawCircle(a.translate(80, 0), 14, Paint()..color = _ink);
      c.drawCircle(knob, 33, Paint()..color = _ink);
      c.drawCircle(knob, 20, Paint()..color = _yellow);
    }
    final em = figure * .745;
    c.type(
      x.toStringAsFixed(3),
      answer.translate(0, em * .32),
      em,
      width: tall ? w * .84 : w * .425,
    );
  }

  Rect sizeAt(int i) {
    final a = parent(sqrt2);
    return i.isEven ? a.center.sheet(a.height, 1 / sqrt2) : a;
  }

  void cuts(Canvas c, double number) {
    final n = number.floor();
    final part = number - n;
    final page = sizeAt(n);
    final turn = part.between(0, .68);
    final grow = part.between(.68, 1);
    final em = figure;
    final label = part < .42 ? n : n + 1;
    if (label > 1) c.type("A$label", answer.translate(0, em * .32), em);
    if (grow > 0) {
      final folded = n.isOdd
          ? Rect.fromPoints(page.topLeft, page.centerRight)
          : Rect.fromPoints(page.topLeft, page.bottomCenter);
      c.block(Rect.lerp(folded, sizeAt(n + 1), grow)!, _stocks[n + 1]);
      return;
    }
    final face = n.isOdd ? page : page.center.sheet(width);
    c.around(page.center, n.isOdd ? 0 : -pi / 2, () {
      c.hinge(
        face,
        turn,
        front: () => c.block(face, _stocks[n]),
        back: (r) => c.block(r, _stocks[n + 1]),
      );
    });
  }
}

void _length(_Table t) {
  final test = t.ref.watch(_test);
  final x = t.ref.watch(_ratio);
  final swing = t.ref.watch(_swing);
  final number = t.ref.watch(_number);
  t.draw((c) {
    final marks = test.between(.58, 1) * (1 - number.between(3, 4));
    if (marks > 0) {
      final edge = t.parent(sqrt2).bottomLeft;
      final rule = Paint()
        ..strokeWidth = 3
        ..color = _ink.withValues(alpha: .62 * marks);
      for (var i = 0; i <= 36; i++) {
        final p = edge.translate(-35, -i * t.width / 20);
        c.drawLine(p.translate(i % 5 == 0 ? -39 : -16, 0), p, rule);
      }
    }
    if (number > 1) {
      t.cuts(c, number);
      return;
    }
    t.compare(c, test, x, swing);
  });
  if (number > 1) {
    t.control(
      t.sizeAt(number.round()),
      number == 4 ? "Find A4 in the poster" : "Fold to A4",
      t.next,
    );
    return;
  }
  void set(double value) => t.move(_ratio, value.clamp(1.17, 1.71), 0);
  void snap() => t.move(_ratio, sqrt2, 260);
  t.control(
    t.parent(1.71).inflate(55),
    "Change the long edge. Ratio ${x.toStringAsFixed(3)}",
    snap,
    drag: (p) => set((t.base.dy - p.dy) / t.width),
    release: () {
      final actual = t.show?.signals.read(_ratio) ?? x;
      t.move(_ratio, actual.snapped, 180);
    },
    adjust: (d) => set(x + d * .04),
  );
  t.control(
    t.parent(sqrt2).topRight.translate(80 + 18 / t.scale, 0).sheet(65, 1),
    "Snap to square root of two",
    snap,
  );
}
