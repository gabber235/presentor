part of "fold_in_half.dart";

final _impression = Signal.constant(0.0, debugLabel: "fresh impression");
final _align = Signal.constant(0.0, debugLabel: "alignment");

Iterable<Script> _checkFit(AnimationRef ref) sync* {
  yield ref.stage("print", (ref) sync* {
    ref.say(
      "This time the whole picture fits. Same space above the name. Same space either side of the petals.",
    );
    yield _impression(1, 1650.ms, curve: Curves.easeInOut);
  });
  yield ref.stage("align", (ref) sync* {
    ref.say("How long did that first sheet have to be?");
    yield _align(1, 690.ms, curve: Curves.easeInOutCubic);
  });
}

extension _Fit on _Table {
  Rect get full => sample.sheet(tall ? min(753, h * .317) : printWidth);
  Rect get half => strip.sheet(full.width / sqrt2);
  Rect get aligned => centre.sheet(tall ? min(948, h * .58) : 702);

  void impressions(Canvas c, double press, double match, double angle) {
    final turn = press.between(.12, .58);
    final ink = press.between(.58, 1);
    if (turn == 0) {
      fold(
        c,
        _mix(angle, 1, press.between(0, .12)),
        label: 1 - press.between(0, .12),
      );
      return;
    }
    final large = Rect.lerp(full, aligned, match)!;
    final small = Rect.lerp(half, aligned, match)!;
    final board = large.expandToInclude(small).inflate(46);
    c.around(board.center, -.038, () {
      c.block(board, _white.withValues(alpha: turn * (1 - match)));
      for (final p in [
        board.topLeft,
        board.topRight,
        board.bottomLeft,
        board.bottomRight,
      ]) {
        c.drawCircle(
          p,
          8,
          Paint()..color = _blue.withValues(alpha: turn * (1 - match)),
        );
      }
    });
    final old = folding(1);
    if (turn < 1) c.outline(old, color: _cream.withValues(alpha: 1 - turn));
    final master = large.shift(
      (tall ? Offset(0, -h * .64) : Offset(-w * .68, 0)) * (1 - turn),
    );
    if (match < 1) c.printFace(master, _yellow);
    final pivot = Offset.lerp(
      old.topCenter.translate(0, old.height / 4),
      small.center,
      turn,
    )!;
    final book = pivot.sheet(_mix(old.width, small.height, turn), 1 / sqrt2);
    c.around(pivot, turn * pi / 2, () => c.block(book, _red));
    if (turn == 1) {
      c.outline(small.inflate(7));
      if (match > 0) c.outline(large.inflate(7), color: _red, weight: 4);
    }
    if (ink > 0) {
      final copy = Rect.lerp(
        large,
        small,
        ink,
      )!.translate(0, -72 * sin(pi * ink));
      c.block(copy.translate(12, 18 + sin(pi * ink) * 45), _shade);
      c.printFace(copy, _sky);
    }
  }
}

void _fit(_Table t) {
  final press = t.ref.watch(_impression);
  t.stock = Color.lerp(_blue, _mint, press.between(.12, .7))!;
  final match = t.ref.watch(_align);
  final angle = t.ref.watch(_angle);
  t.draw((c) => t.impressions(c, press, match, angle));
  t.control(
    t.full.expandToInclude(t.half),
    match > .5 ? "Separate the two prints" : "Match both prints at equal width",
    () {
      if (t.show?.position.value.stage == 0) {
        t.next();
        return;
      }
      t.move(_align, match > .5 ? 0 : 1, 690);
    },
  );
}
