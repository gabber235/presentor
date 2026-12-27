part of "fold_in_half.dart";

final _return = Signal.constant(0.0, debugLabel: "poster return");
final _angle = Signal.constant(0.0, debugLabel: "hinge");

Iterable<Script> _startAgain(AnimationRef ref) sync* {
  yield ref.stage("a0", (ref) sync* {
    ref.say("Our poster starts out on A zero.");
    yield _return(1, 780.ms, curve: Curves.easeInOutCubic);
  });
  yield ref.stage("a1", (ref) sync* {
    ref.say(
      "Bring the two short edges together. The shape you get is called A one. Let's stand it up.",
    );
    yield _angle(1, 1100.ms, curve: Curves.easeInOut);
  });
}

extension _Original on _Table {
  Rect get original => printCentre.sheet(printWidth);

  void fold(Canvas c, double angle, {double label = 1}) {
    final r = original;
    c.outline(r);
    c.hinge(
      r,
      angle,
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
    final em = min(w * .27, 438.0);
    c.type(
      "A0",
      heading.translate(0, em * .32),
      em,
      color: _ink.withValues(alpha: label),
    );
  }
}

void _fold(_Table t) {
  final enter = t.ref.watch(_return);
  final crop = t.ref.watch(_crop);
  final angle = t.ref.watch(_angle);
  final r = t.original;
  t.draw((c) {
    if (enter < 1) {
      c.save();
      c.translate(-t.w * enter, 0);
      t.square(c, 1, 1, crop);
      c.restore();
    }
    c.translate(t.w * (1 - enter), 0);
    t.fold(c, angle);
  });
  t.control(
    r,
    angle < 1 ? "Fold A0 into A1" : "Unfold A1",
    () {
      if (t.show?.position.value.stage == 0 && angle < 1) {
        t.next();
        return;
      }
      t.move(_angle, angle > .5 ? 0 : 1, 850);
    },
    drag: (p) => t.move(
      _angle,
      acos(((p.dy - r.center.dy) / (r.height / 2)).clamp(-1, 1)) / pi,
      0,
    ),
    adjust: (d) => t.move(_angle, (angle + d * .125).clamp(0, 1)),
  );
}
