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
    yield _ratio(1.63, 580.ms, curve: Curves.easeInOut);
    yield _ratio(sqrt2, 840.ms, curve: Curves.easeInOutCubic);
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
  double get width => tall ? min(h * .357, 801) : min(570, w * .343);
  Offset get base => tall ? at(.468, .92) : at(.285, .94);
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
      c.outline(guide, color: contrast);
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
      c.contact(r);
      c.block(r, _red);
      c.light(r);
      if (stand == 1) gauge(c, end, r, x);
    }
    final em = figure * .774;
    final pos = tall ? answer : at(.741, .49);
    c.type(
      x.toStringAsFixed(3),
      pos.translate(0, em * .32),
      em,
      width: tall ? w * .88 : w * .441,
      color: contrast.withValues(alpha: stand.between(.45, 1)),
    );
  }

  Offset get notch => parent(sqrt2).topRight.translate(tall ? 96 : 72, 0);

  void gauge(Canvas c, Rect sheet, Rect folded, double ratio) {
    final matched = ratio == sqrt2;
    final top = sheet.top;
    final gap = (top - folded.top).abs();
    final ink = Paint()
      ..color = _white
      ..strokeWidth = 5;
    final rim = Paint()
      ..color = matched ? _lime : _yellow
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke;
    c.drawRect(sheet.inflate(4), rim);
    if (!matched) {
      final miss = Rect.fromLTRB(
        sheet.left,
        min(top, folded.top),
        sheet.right,
        max(top, folded.top),
      );
      c.block(miss, _yellow);
      c.save();
      c.clipRect(miss);
      for (var x = miss.left - miss.height; x < miss.right; x += 38) {
        c.drawLine(
          Offset(x, miss.bottom),
          Offset(x + miss.height, miss.top),
          Paint()
            ..strokeWidth = 9
            ..color = const Color(0x653a230a),
        );
      }
      c.restore();
      c.drawLine(folded.topLeft, folded.topRight, ink);
      c.drawLine(sheet.topLeft, sheet.topRight, rim);
      final mid = miss.center;
      if (gap > 44) {
        final pen = Paint()
          ..color = _ink
          ..strokeWidth = 6
          ..style = PaintingStyle.stroke;
        c.drawLine(
          miss.topCenter.translate(0, 7),
          miss.bottomCenter.translate(0, -7),
          pen,
        );
        for (final sign in [-1, 1]) {
          final tip = mid.translate(0, sign * (gap / 2 - 7));
          c.drawPath(
            Path()
              ..moveTo(tip.dx - 12, tip.dy - sign * 13)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(tip.dx + 12, tip.dy - sign * 13),
            pen,
          );
        }
      }
    }
    final knob = sheet.topRight;
    final radius = tall ? 55.0 : 38.0;
    c.drawLine(parent(sqrt2).topRight, notch, ink);
    c.drawCircle(notch, radius * .44, Paint()..color = _white);
    c.drawCircle(notch, radius * .27, Paint()..color = _night);
    c.drawCircle(knob, radius + 5, Paint()..color = _night);
    c.drawCircle(knob, radius, Paint()..color = rim.color);
    c.save();
    c.translate(knob.dx, knob.dy);
    c.scale(radius);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .16
      ..color = _ink
      ..strokeCap = StrokeCap.round;
    if (matched) {
      c.drawPath(
        Path()
          ..moveTo(-.47, 0)
          ..lineTo(-.12, .35)
          ..lineTo(.51, -.39),
        pen,
      );
    } else {
      for (final sign in [-1, 1]) {
        c.drawPath(
          Path()
            ..moveTo(-.34, sign * .17)
            ..lineTo(0, sign * .5)
            ..lineTo(.34, sign * .17),
          pen,
        );
      }
    }
    c.restore();
  }

  Rect sizeAt(int i) {
    if (i == 1) return parent(sqrt2);
    final pivot = tall ? at(.5, .635) : at(.315, .5);
    if (i.isEven) {
      return pivot.sheet(tall ? w * .961 : min(w * .585, h * 1.17), 1 / sqrt2);
    }
    return pivot.sheet(tall ? min(w * .92, h * .448) : min(w * .53, h * .68));
  }

  void cuts(Canvas c, double number) {
    final n = number.floor();
    final part = number - n;
    final page = sizeAt(n);
    final turn = part.between(0, .68);
    final grow = part.between(.68, 1);
    final em = figure;
    final label = part < .42 ? n : n + 1;
    if (label > 1) {
      c.type("A$label", answer.translate(0, em * .32), em, color: contrast);
    }
    if (grow > 0) {
      final folded = n.isOdd
          ? Rect.fromPoints(page.topLeft, page.centerRight)
          : Rect.fromPoints(page.topLeft, page.bottomCenter);
      final r = Rect.lerp(folded, sizeAt(n + 1), grow)!;
      c.contact(r);
      c.block(r, _stocks[n + 1]);
      c.light(r);
      return;
    }
    final face = n.isOdd ? page : page.center.sheet(page.height);
    if (turn == 0) c.contact(page);
    c.around(page.center, n.isOdd ? 0 : -pi / 2, () {
      c.hinge(
        face,
        turn,
        front: () {
          c.block(face, _stocks[n]);
          c.light(face);
        },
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
  t.stock = Color.lerp(_cream, _night, test.between(.09, .73))!;
  for (final (step, color) in [_clay, _blue, _yellow].indexed) {
    t.stock = Color.lerp(t.stock, color, (number - step).between(1.26, 1.94))!;
  }
  t.draw((c) {
    final marks = test.between(.58, 1) * (1 - number.between(1, 1.4));
    if (marks > 0) {
      final edge = t.parent(sqrt2).bottomLeft;
      final rule = Paint()
        ..strokeWidth = 3
        ..color = _white.withValues(alpha: .7 * marks);
      for (var i = 0; i <= 34; i++) {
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
  t.control(t.notch.sheet(65, 1), "Snap to square root of two", snap);
}
