part of "../traffic_jam.dart";

final _follow = Signal.constant(-1, debugLabel: "follow car or jam");
final _waveClock = Signal.constant(27.0, debugLabel: "wave replay");

extension on _Page {
  _Ring get waveRing => tall
      ? _Ring(Offset(.5 * w, .672 * h), math.min(.45 * w, .274 * h), sun: .68)
      : _Ring(Offset(w * .669, h / 2), math.min(h * .419, w * .274), sun: .68);

  void directions(_Ring ring, double cars, double jam) {
    final width = w * (tall ? .48 : .302);
    final x = tall ? w * .5 : w * .205;
    final gap = tall ? math.min(.25 * w, .16 * h) : .222 * h;
    for (final (back, progress) in [(false, cars), (true, jam)]) {
      if (progress <= 0) continue;
      final center = Offset(
        x,
        (tall ? h * .21 : h * .5) + (back ? 1 : -1) * gap * .5,
      );
      final color = back ? _orange : _ink;
      final opacity = math.min(1.0, progress * 3);
      words(
        back ? "Jam" : "Cars",
        center.translate(width * .194, 0),
        width * (back ? .54 : .58),
        opacity: opacity,
      );
      layers.add((canvas) {
        canvas
          ..arrow(
            center.translate(-width * .36, 0),
            back ? math.pi : 0,
            width * .29,
            color.withValues(alpha: opacity),
          )
          ..sweep(
            ring,
            back ? -3.08 : -2.48,
            (back ? -2.74 : 2.2) * progress,
            color.withValues(alpha: opacity),
          );
      });
    }
  }
}

extension on Canvas {
  void arrow(Offset center, double angle, double length, Color color) {
    save();
    translate(center.dx, center.dy);
    rotate(angle);
    scale(length / 190);
    drawPath(
      Path()
        ..moveTo(-95, -13)
        ..lineTo(41, -13)
        ..lineTo(4, -48)
        ..lineTo(22, -68)
        ..lineTo(95, 0)
        ..lineTo(22, 68)
        ..lineTo(4, 48)
        ..lineTo(41, 13)
        ..lineTo(-95, 13)
        ..close(),
      Paint()..color = color,
    );
    restore();
  }

  void sweep(_Ring ring, double start, double arc, Color color) {
    final radius = ring.r * .608;
    final end = start + arc;
    final tangent = end + arc.sign * math.pi / 2;
    drawArc(
      Rect.fromCircle(center: ring.center, radius: radius),
      start,
      arc,
      false,
      _line(color, ring.r * .057),
    );
    pointer(
      ring.center +
          Offset.fromDirection(end, radius) +
          Offset.fromDirection(tangent, ring.r * .13),
      tangent - math.pi / 2,
      ring.r * .108,
      color,
    );
  }
}

void _wave(_Page page) {
  final wide = page.waveRing;
  final second = page.stage == 1;
  final t = page.t;
  final roll = second ? 1.0 : _ease(t, 0, .12);
  final offset = page.rotation;
  if (roll < 1) {
    for (var i = 0; i < 3; i++) {
      page.strip(
        i,
        page.row(i, 3),
        _times[i],
        flat: 1 - roll,
        ring: wide,
        opacity: i == 2 ? 1 - roll : 1 - _ease(roll, 0, .62),
      );
    }
  }
  final clock = second
      ? math.min(14 + 13 * t, page.ref.watch(_waveClock))
      : 5.3 + math.max(0.0, 9.9 * t - 1.2);
  page.background = Color.lerp(_afternoon, _dusk, (clock - 5.3) / 21.7)!;
  final frame = _braked.at(clock);
  final near = _ease(clock, 16, 19.2) * (1 - _ease(clock, 25.55, 27));
  final focus =
      ((_braked.at(21).position(0) + offset) * _turn / Traffic.lap + math.pi) %
          _turn -
      math.pi;
  final ring = wide.focus(page.closeRoad(focus, sun: .68), near);
  final follow = page.ref.watch(_follow);
  final slow = frame.slowest();
  double angle(int i) => _turn * (frame.position(i) + offset) / Traffic.lap;
  page
    ..layers.add((canvas) {
      if (roll == 0) return;
      if (roll < 1) {
        canvas.saveLayer(
          null,
          Paint()..color = _white.withValues(alpha: _ease(roll, .56)),
        );
      }
      ring
        ..road(canvas)
        ..cars(canvas, frame, offset, contrast: page.contrast);
      if (roll < 1) canvas.restore();
      if (follow == -1) return;
      final a = angle(follow == 0 ? 0 : slow);
      canvas.pointer(
        ring.point(a, .93),
        a + ring.turn + math.pi,
        ring.r * .062,
        follow == 0 ? _ink : _orange,
      );
    })
    ..directions(
      wide,
      second ? 1 - _ease(near, 0, .2) : _ease(t, .18, .52),
      second ? _ease(t, 0, .15) * (1 - _ease(near, 0, .2)) : 0,
    );
  if (near > .78) {
    final reveal = _ease(near, .78);
    for (final (label, sign) in [("Jam", -1), ("Cars", 1)]) {
      final center = Offset(page.w * (.5 + sign * .213), page.h * .183);
      page.words(label, center, page.w * .183, opacity: reveal);
      page.layers.add((canvas) {
        canvas.arrow(
          center.translate(page.w * .158 * sign, 0),
          sign < 0 ? math.pi : 0,
          page.w * .087,
          (sign < 0 ? _orange : _ink).withValues(alpha: reveal),
        );
      });
    }
  }
  void track(int index) {
    page.play(
      act((tx) {
        tx.set(_follow, index);
        if (!second || clock < 26.98) return nothing;
        return _waveClock(27, 13.seconds, from: 14, curve: Curves.linear);
      }),
    );
    if (!second && t == 1) page.next();
  }

  if (roll < 1) return;
  final screen = Offset.zero & Size(page.w, page.h);
  if (frame.velocity[slow] < 1.5) {
    for (final (i, speed) in frame.velocity.indexed) {
      if (speed >= 1.5 || i == 0) continue;
      if (!screen.contains(ring.point(angle(i)))) continue;
      page.button(
        i == slow ? "Follow the jam" : "Follow the jam at car ${i + 1}",
        ring.point(angle(i)),
        ring.r * .2,
        ring.r * .2,
        () => track(1),
      );
    }
  }
  if (!screen.contains(ring.point(angle(0)))) return;
  page.button(
    "Follow the white dot",
    ring.point(angle(0)),
    ring.r * .22,
    ring.r * .22,
    () => track(0),
  );
}
