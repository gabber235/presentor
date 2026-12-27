part of "fold_in_half.dart";

final _scrap = Signal.constant(0.0, debugLabel: "square");
final _half = Signal.constant(0.0, debugLabel: "square fold");
final _crop = Signal.constant(0.0, debugLabel: "fill");

Iterable<Script> _trySquare(AnimationRef ref) sync* {
  yield ref.stage("square", (ref) sync* {
    ref.say("Try it with a square.");
    yield _scrap(1, 850.ms, curve: Curves.easeInOutCubic);
  });
  yield ref.stage("narrow", (ref) sync* {
    ref.say("Half a square is tall and narrow.");
    yield _half(1, 1250.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("clipped", (ref) sync* {
    ref.say(
      "Make our square picture big enough to fill that, and we've clipped the flower. Make it smaller and look at the space we have left.",
    );
    yield _crop(1, 590.ms, curve: Curves.easeInOut);
  });
}

extension _Square on _Table {
  double get side => tall ? min(h * .435, 927) : min(910, w * .476);
  Offset get sample => tall ? at(.5, .263) : at(.30, .5);
  Offset get strip => tall ? at(.5, .742) : at(.755, .5);

  void square(Canvas c, double enter, double fold, double crop) {
    final s = side;
    final crease = fold.between(0, .63);
    final slide = fold.between(.58, 1);
    if (enter < 1) {
      c.save();
      c.translate(tall ? 0 : -w * enter, tall ? -h * enter : 0);
      poster(c, 0, 1, withdraw: enter.between(0, .23));
      c.restore();
    }
    final start = tall ? at(.5, 1.4) : at(1.35, .5);
    final pos = Offset.lerp(start, Offset.lerp(centre, sample, crease), enter)!;
    final scrap = pos.sheet(s, 1);
    c.around(pos, -.104, () {
      c.block(scrap.inflate(9), _red);
      c.block(scrap, _stocks[5]);
    });
    c.around(pos, .15 * (1 - enter), () {
      c.block(scrap.shift(const Offset(9, 13)), _shade);
      c.printFace(scrap, _yellow);
    });
    if (fold <= 0) return;
    final target = strip.sheet(s / 2, 2);
    final page = Offset.lerp(
      centre,
      strip.translate(s / 4, 0),
      crease,
    )!.sheet(s, 1);
    c.save();
    c.around(page.center, -pi / 2, () {
      c.hinge(
        page,
        crease,
        front: () {
          c.around(page.center, pi / 2, () => c.printFace(page, _yellow));
        },
        back: (r) => c.block(r, _white),
      );
    });
    c.restore();
    if (slide == 0) return;
    c.save();
    c.clipRect(target);
    final print = target.center
        .translate(-s * (1 - slide), 0)
        .sheet(s * (1 + crop) / 2, 1);
    c.printFace(print, _yellow);
    c.restore();
    c.drawRect(
      target,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _ink
        ..strokeWidth = 4,
    );
  }
}

void _square(_Table t) {
  final enter = t.ref.watch(_scrap);
  t.stock = Color.lerp(_cream, _clay, enter.between(.4, 1))!;
  final fold = t.ref.watch(_half);
  final crop = t.ref.watch(_crop);
  t.draw((c) => t.square(c, enter, fold, crop));
  if (fold < 1) {
    t.control(t.centre.sheet(t.side, 1), "Fold the square in half", t.next);
    return;
  }
  final target = t.strip.sheet(t.side / 2, 2);
  t.control(
    target.inflate(24),
    crop > .5 ? "Keep all the petals" : "Fill the height",
    () {
      if (t.show?.position.value.stage == 1 && crop < .5) {
        t.next();
        return;
      }
      t.move(_crop, crop > .5 ? 0 : 1, 550);
    },
    drag: (p) => t.move(_crop, 1 - p.dy.between(target.top, target.bottom), 0),
    adjust: (d) => t.move(_crop, (crop + d * .1).clamp(0, 1)),
  );
}
