part of "../traffic_jam.dart";

extension on _Page {
  _Ring get experimentClose => closeRoad(math.pi - .31, sun: .23);
  Offset get stopTitle => Offset(.5 * w, h * (tall ? .209 : .172));
  double get stopWidth => w * (tall ? .71 : .487);
}

final _start = Signal.constant(-1.0, debugLabel: "first lap");

void _experiment(_Page page) {
  final stage = page.stage;
  final t = page.t;
  final start = page.ref.watch(_start);
  final moving = start >= 0;
  final count = stage == 0 ? t : 1.0;
  final speed = stage == 0
      ? 0.0
      : stage == 1
      ? _ease(t)
      : 1.0;
  final stop = stage == 2 ? t : 0.0;
  final zoom = _ease(stop, .26, .77);
  page.background = Color.lerp(_sky, _noon, zoom)!;
  final ring = page.circuit.focus(page.experimentClose, zoom);
  final heading = _ease(count, .15, .55) * (1 - _ease(stop, .22, .39));
  final at = page.title;
  final shift = page.tall
      ? page.h * .084
      : math.min(page.h * .129, page.w * .074);
  final width = page.column;
  final phase = page.phase;
  final angle = moving ? (phase - start) * _turn : 0.0;
  page
    ..words("230 m", at, width, opacity: 1 - _ease(count, 0, .15))
    ..words(
      "22",
      at.translate(0, -shift * speed * .72),
      width * .728,
      leading: .76,
      opacity: heading,
    )
    ..words(
      "30 km/h",
      at.translate(0, shift * 1.52),
      width * .68,
      opacity: speed * heading,
    )
    ..words(
      page.tall ? "They\nstopped." : "They stopped.",
      page.stopTitle,
      page.stopWidth,
      opacity: _ease(stop, .73, .9),
    )
    ..layers.add((canvas) {
      ring.road(canvas);
      if (count < .28) {
        canvas.drawCircle(
          ring.center,
          ring.r,
          _line(
            _blue.withValues(alpha: 1 - _ease(count, 0, .28)),
            ring.r * .04,
          ),
        );
      }
      if (!moving && stop == 0) {
        canvas.fan(
          ring.center,
          ring.r * .663,
          _white.withValues(alpha: .6 * _ease(count, .76)),
          phase,
        );
      }
      for (var i = 0; i < Traffic.count; i++) {
        final size = _ease(count, i * .04, i * .04 + .15);
        final pose = _driver(i, angle, stop);
        canvas.car(
          ring.point(pose.angle),
          pose.angle + ring.turn,
          ring.r * _carScale * size,
          pose.color,
          stopped: stop > .82 && pose.color == _orange,
          contrast: page.contrast,
        );
      }
    });
  if (stage == 2) return;
  page.button(
    "Start the drivers",
    ring.center,
    ring.r * 1.45,
    ring.r * 1.45,
    () {
      if (!moving) {
        page.play(
          act((tx) {
            tx.set(_start, tx.read(_phase));
            return nothing;
          }),
        );
      }
      if (stage == 0) page.next();
    },
  );
}

({double angle, Color color}) _driver(int i, double phase, double time) {
  final base = _turn * i / Traffic.count;
  final approach = phase + base + time * 1.41;
  final distance = (phase + base + 1.41) % _turn - math.pi;
  final density = math.exp(-distance * distance / .98);
  final compression = .46 * distance * density * _ease(time, .18, .97);
  final delay = _ease(time, .54, .8) * density;
  final hold = math.max(0.0, time - .75) * 1.41 * math.min(1.0, density * 1.3);
  return (
    angle: approach - compression - hold,
    color: delay > .75
        ? _orange
        : delay > .38
        ? _lime
        : _ink,
  );
}

extension on Canvas {
  void fan(Offset center, double radius, Color color, double phase) {
    final ray = Path()
      ..moveTo(.37, 0)
      ..lineTo(.976, .218)
      ..lineTo(.96, .274)
      ..lineTo(.37, .021)
      ..close();
    final paint = Paint()..color = color;
    save();
    translate(center.dx, center.dy);
    rotate(phase * _turn);
    scale(radius);
    for (var i = 0; i < 56; i++) {
      drawPath(ray, paint);
      rotate(_turn / 56);
    }
    restore();
  }
}
