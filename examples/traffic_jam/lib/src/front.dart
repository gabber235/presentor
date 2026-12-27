part of "../traffic_jam.dart";

void _front(_Page page) {
  final answer = page.stage == 1;
  final t = page.t;
  final join = answer ? 1.0 : _ease(t, 0, .14);
  final reveal = answer ? _ease(t) : 0.0;
  final time = answer ? 25.6 : _mix(18.5, 25.6, ((t - .14) / .86).clamp(0, 1));
  final fleet = _braked.at(time);
  final close = page.closeUp;
  final postAngle = .03;
  final post = close.point(postAngle, 1.116);
  final camera = _braked.at(25).position(0);
  final width = page.w;
  final height = page.h;
  final center = Offset(width / 2, height * (page.tall ? .26 : .18));
  if (join < 1) page.trial(1, 1, leave: join);
  page
    ..words(
      page.tall ? "What went\npast you?" : "What went past you?",
      center,
      width * .873,
      opacity: join * (1 - _ease(reveal, 0, .48)),
    )
    ..words(
      "A wave.",
      center,
      width * (page.tall ? .78 : .49),
      opacity: _ease(reveal, .48),
    )
    ..layers.add((canvas) {
      if (join == 0) return;
      if (join < 1) {
        canvas.saveLayer(null, Paint()..color = _white.withValues(alpha: join));
      }
      close.road(canvas);
      canvas
        ..drawLine(
          post,
          close.point(postAngle, 1.07),
          _line(_ink, close.r * .011),
        )
        ..drawCircle(post, close.r * .025, Paint()..color = _ink)
        ..drawCircle(post, close.r * .013, Paint()..color = _white);
      for (var i = Traffic.count - 1; i >= 0; i--) {
        final angle =
            (fleet.position(i) - camera) / Traffic.lap * _turn + postAngle;
        final anchor = close.point(angle);
        final pin = i == 0;
        if (pin && join < 1) continue;
        canvas.car(
          anchor,
          angle,
          close.r * .00258,
          _speed(fleet.velocity[i]),
          dot: pin,
          contrast: page.contrast,
        );
      }
      if (join < 1) canvas.restore();
    });
  if (join < 1) {
    final angle =
        (fleet.position(0) - camera) / Traffic.lap * _turn + postAngle;
    page.layers.add((canvas) {
      canvas.car(
        Offset.lerp(page.automatic, close.point(angle), join)!,
        angle * join,
        _mix(page.carScale, close.r * .00258, join),
        Color.lerp(_white, _speed(fleet.velocity[0]), join)!,
        dot: join > .5,
      );
    });
  }
  if (!answer) {
    page.button(
      "What went past you?",
      post,
      width * .12,
      width * .12,
      page.next,
    );
    return;
  }
  final icon = Offset(width * .91, height * (page.tall ? .84 : .17));
  final r = math.max(19.0, width * .031);
  page
    ..layers.add((canvas) {
      final color = _ink.withValues(alpha: reveal);
      canvas
        ..drawArc(
          Rect.fromCircle(center: icon, radius: r),
          .5,
          5.5,
          false,
          _line(color, r * .24),
        )
        ..pointer(icon.translate(r, r * .12), -.32, r * .45, color);
    })
    ..button("Start over", icon, r * 3, r * 3, () {
      page.play(
        act((tx) {
          tx
            ..set(_rotation, 0.0)
            ..set(_steady, false)
            ..set(_time, 30.0)
            ..set(_seat, 2)
            ..set(_ride, 0.0)
            ..set(_start, -1.0)
            ..set(_follow, -1)
            ..set(_waveClock, 27.0);
          return nothing;
        }),
      );
      page.show?.jumpTo(PresentationPosition.start);
    });
}
