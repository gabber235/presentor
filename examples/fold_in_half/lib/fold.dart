part of "fold_in_half.dart";

final _return = Signal.constant(0.0, debugLabel: "poster return");
final _angle = Signal.constant(0.0, debugLabel: "hinge");
final _creased = Signal.constant(false, debugLabel: "creased");

Iterable<Script> _startAgain(AnimationRef ref) sync* {
  yield ref.stage("a0", (ref) sync* {
    ref.say("Our poster starts out on A zero.");
    yield _return(1, 780.ms, curve: Curves.easeInOutCubic);
  });
  yield ref.stage("a1", (ref) sync* {
    ref.say(
      "Bring the two short edges together. The shape you get is called A one. Let's stand it up.",
    );
    ref.set(_creased, true);
    yield _angle(1, 1100.ms, curve: Curves.easeInOut);
  });
}

extension _Original on _Table {
  Rect get original => printCentre.sheet(printWidth);

  Rect folding(double angle) {
    final wide = min(h * .68, w * .51);
    final start = tall
        ? at(.5, .628).sheet(min(w * .90, h * .455))
        : at(.724, .5).sheet(wide);
    final width = tall ? w * .923 : min(w * .598, h * 1.075);
    final end = (tall ? at(.5, .54) : at(.67, .497))
        .translate(0, width * sqrt2 / 4)
        .sheet(width);
    return Rect.lerp(
      start,
      end,
      Curves.easeInOut.transform(angle.between(.28, 1)),
    )!;
  }

  double angleAt(double y) {
    if (y <= folding(1).top) return 1;
    if (y >= folding(0).bottom) return 0;
    var low = 0.0;
    var high = 1.0;
    while (high - low > .00001) {
      final angle = (low + high) / 2;
      final sheet = folding(angle);
      final edge = sheet.center.dy + sheet.height / 2 * angle.projection;
      if (edge > y) {
        low = angle;
      } else {
        high = angle;
      }
    }
    return (low + high) / 2;
  }

  void fold(Canvas c, double angle, {double label = 1, bool creased = false}) {
    final r = folding(angle);
    c.outline(r.inflate(10), color: _white.withValues(alpha: .74), weight: 3);
    c.contact(
      Rect.fromLTRB(
        r.left,
        r.top,
        r.right,
        r.center.dy + r.height / 2 * max(angle.projection, 0),
      ),
    );
    c.hinge(
      r,
      angle,
      creased: creased,
      front: () => c.printFace(r, _yellow),
      back: (face) {
        c.block(face, _red);
        c.type(
          "A1",
          face.center.translate(0, face.height * .19),
          face.height * .59,
        );
      },
    );
    final em = tall ? min(585.0, h * .245) : min(510.0, w * .275);
    final p = tall ? at(.5, .151) : at(.19, .5);
    c.type(
      "A0",
      p.translate(0, em * .32),
      em,
      color: _white.withValues(alpha: label),
    );
  }
}

void _fold(_Table t) {
  final enter = t.ref.watch(_return);
  final crop = t.ref.watch(_crop);
  final angle = t.ref.watch(_angle);
  final creased = t.ref.watch(_creased);
  final r = t.folding(0);
  t.stock = Color.lerp(_clay, _blue, enter)!;
  t.draw((c) {
    if (enter < 1) {
      c.save();
      c.translate(-t.w * enter, 0);
      t.square(c, 1, 1, crop);
      c.restore();
    }
    c.translate(t.w * (1 - enter), 0);
    t.fold(c, angle, creased: creased);
  });
  void bend(double target, int ms) {
    t.show?.scripts.play(
      act((tx) {
        tx.set(_creased, true);
        return _angle(target, ms.ms, curve: Curves.easeInOut);
      }),
      key: _angle,
    );
  }

  t.control(
    r.expandToInclude(t.folding(1).intersect(Offset.zero & t.size)),
    angle < 1 ? "Fold A0 into A1" : "Unfold A1",
    () {
      if (t.show?.position.value.stage == 0 && angle < 1) {
        t.next();
        return;
      }
      bend(angle > .5 ? 0 : 1, 850);
    },
    drag: (p) => bend(t.angleAt(p.dy), 0),
    adjust: (d) => bend((angle + d * .125).clamp(0, 1), 320),
  );
}
