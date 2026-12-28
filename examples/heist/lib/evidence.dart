part of "heist.dart";

enum _Shot { mail, drawer, grid, bolts, prize, piece, order, send, attachment }

class _Evidence extends Slide {
  const _Evidence(this.id, this.seconds, this.note, this.shot);
  @override
  final String id;
  final int seconds;
  final String note;
  final _Shot shot;

  @override
  bool get hasFooter => false;
  @override
  Turn turn(AnimationRef ref) => const Turn.cut();
  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("hold", (ref) sync* {
      ref
        ..say(note)
        ..plan(seconds.seconds);
    });
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(1920, 1080),
      painter: _Photograph(shot, context.slide.ink.computeLuminance() > .5),
    ),
  );
}

class _Photograph extends CustomPainter {
  const _Photograph(this.shot, this.dark);
  final _Shot shot;
  final bool dark;

  @override
  bool shouldRepaint(_Photograph oldDelegate) =>
      oldDelegate.shot != shot || oldDelegate.dark != dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 1920, size.height / 1080);
    final desk = _Desk(canvas, dark);
    if (shot != _Shot.order) _Set(canvas, dark).room(.83);
    switch (shot) {
      case _Shot.mail:
        desk.mail();
      case _Shot.drawer:
        desk.drawer();
      case _Shot.grid:
        desk.grid();
      case _Shot.bolts:
        desk.bolts();
      case _Shot.prize:
        desk.prize();
      case _Shot.piece:
        desk.piece();
      case _Shot.order:
        desk.order();
      case _Shot.send:
        desk.send();
      case _Shot.attachment:
        desk.attachment();
    }
  }
}

class _Desk {
  _Desk(this.c, this.dark);
  final Canvas c;
  final bool dark;
  final p = Paint();
  final clue = _Wallet.evidence;

  void printStrip() {
    c
      ..drawRect(
        const Rect.fromLTRB(-.75, -.75, 41.75, 9.75),
        p..color = _paper,
      )
      ..drawPath(clue.strip, p..color = _night);
  }

  void pencil() {
    final nib = Path()
      ..moveTo(0, 0)
      ..lineTo(139, -41)
      ..lineTo(139, 41)
      ..close();
    c
      ..drawPath(nib, p..color = _paper)
      ..drawPath(
        Path()
          ..lineTo(139, 0)
          ..lineTo(139, 41)
          ..close(),
        p..color = const Color(0xFFCA7D45),
      )
      ..drawPath(
        Path()
          ..lineTo(43, -13)
          ..lineTo(43, 13)
          ..close(),
        p..color = _night,
      )
      ..drawRect(const Rect.fromLTRB(138, -41, 1010, 41), p..color = _red)
      ..drawRect(const Rect.fromLTRB(138, -41, 1010, 14), p..color = _sun)
      ..drawRect(
        const Rect.fromLTRB(138, -41, 1010, -21),
        p..color = const Color(0xFFFFEBA7),
      );
    for (final x in [173.0, 197.0]) {
      c.drawRect(Rect.fromLTWH(x, -41, 11, 82), p..color = _ink);
    }
    c
      ..drawRect(
        const Rect.fromLTRB(936, -41, 1018, 41),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -41),
            const Offset(0, 41),
            [_mint, _paper, _blue, _ink],
            [0, .32, .55, 1],
          ),
      )
      ..drawRRect(
        RRect.fromRectAndCorners(
          const Rect.fromLTRB(1018, -41, 1100, 41),
          topRight: const Radius.circular(24),
          bottomRight: const Radius.circular(24),
        ),
        p..color = _red,
      );
  }
}
