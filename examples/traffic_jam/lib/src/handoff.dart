part of "../traffic_jam.dart";

const _times = [3.5, 4.5, 5.3];
final _replays = [
  for (final time in _times) Signal.constant(1.0, debugLabel: "replay $time"),
];

extension on _Page {
  double row(int index, double count) =>
      h * (.5 + (index - (count - 1) / 2) * .316 + (tall ? .04 : 0));

  void strip(
    int index,
    double y,
    double time, {
    double flat = 1,
    _Ring? ring,
    double opacity = 1,
  }) {
    final frame = _braked.at(time);
    final track = ring ?? brakeView(frame, rotation);
    final unit = _mix(
      track.r * _turn / Traffic.lap,
      tall ? w * .0235 : math.min(w, h * 1.79) * .0206,
      flat,
    );
    final scale =
        unit * Traffic.lap / _turn * _carScale * (tall ? 1 + .38 * flat : 1);
    final theta = _turn * (frame.position(0) + rotation) / Traffic.lap;
    final start = (theta + track.turn + math.pi) % _turn - math.pi;
    final anchor = Offset(w * (tall ? .88 : .87), y);
    final axis = Offset.lerp(track.point(theta), anchor, flat)!;
    final curvature = (1 - flat) * _turn / Traffic.lap;
    Offset point(double metres) {
      if (curvature == 0) return axis.translate(metres * unit, 0);
      final a = start * (1 - flat);
      final b = a + curvature * metres;
      return axis +
          Offset(math.sin(b) - math.sin(a), math.cos(a) - math.cos(b)) *
              (unit / curvature);
    }

    final marker = frame.slowest(4);
    final alpha = opacity * _ease(flat, .72);
    layers.add((canvas) {
      final path = Path();
      final dashes = Path();
      final cut = tall ? -44.0 : -34.5;
      for (var i = -125; i <= 125; i++) {
        final p = point(i * .4);
        if (i == -125) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
        if (i * .4 < cut || i % 4 < 2) {
          dashes.moveTo(p.dx, p.dy);
        } else {
          dashes.lineTo(p.dx, p.dy);
        }
      }
      canvas
        ..drawPath(path, _line(_white.withValues(alpha: opacity), scale * 54))
        ..drawPath(dashes, _line(_sky.withValues(alpha: opacity), scale));
      for (var i = 3; i >= 0; i--) {
        final distance = frame.position(i) - frame.position(0);
        final p = point(distance);
        canvas.car(
          p,
          start * (1 - flat) + distance * curvature,
          scale,
          _speed(frame.velocity[i]),
          dot: i == 0,
          contrast: contrast,
          opacity: opacity,
        );
        if (i == marker) {
          canvas.pointer(
            p.translate(0, -scale * 19),
            0,
            scale * 6.6,
            _ink.withValues(alpha: alpha),
          );
        }
      }
    });
    words(
      "${_times[index]} s",
      tall ? Offset(w / 2, y - h * .102) : Offset(w * .093, y),
      w * (tall ? .26 : .099),
      opacity: alpha,
    );
  }
}

extension on Canvas {
  void pointer(Offset tip, double angle, double radius, Color color) {
    save();
    translate(tip.dx, tip.dy);
    rotate(angle);
    drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(-radius, -radius * 1.65)
        ..lineTo(radius, -radius * 1.65)
        ..close(),
      Paint()..color = color,
    );
    restore();
  }
}

void _handoff(_Page page) {
  final p = _ease(page.t);
  final stage = page.stage;
  page.background = Color.lerp(_noon, _afternoon, stage == 0 ? p : 1)!;
  if (stage < 2) {
    page.widgets.add(
      GestureDetector(behavior: HitTestBehavior.opaque, onTap: page.next),
    );
  }
  if (stage == 0 && p < 1) {
    final rotation = page.rotation;
    page.layers.add((canvas) {
      canvas.saveLayer(
        null,
        Paint()..color = _white.withValues(alpha: 1 - _ease(p, 0, .4)),
      );
      page.brakeView(_braked.at(4.5 - p), rotation)
        ..road(canvas)
        ..cars(canvas, _braked.at(4.5 - p), rotation, contrast: page.contrast);
      canvas.restore();
    });
  }
  for (var i = 0; i <= stage; i++) {
    final replay = page.ref.watch(_replays[i]);
    final y = page.row(i, stage == 0 ? 1 : stage + p);
    final time = i == 0 && p < 1 && stage == 0
        ? 4.5 - p
        : _times[i] - 1 + replay;
    page.strip(
      i,
      y,
      time,
      flat: stage == 0 ? p : 1,
      opacity: stage == i && i > 0 ? p : 1,
    );
    final row = i;
    page.button(
      "Replay ${_times[i]} seconds",
      Offset(page.w / 2, y),
      page.w,
      page.h * (page.tall ? .284 : .235),
      () {
        page.play(
          _replays[row](
            1,
            1.seconds,
            from: 0,
            curve: Curves.linear,
          ).keyed("row $row"),
        );
      },
    );
  }
  if (stage > 0) {
    final x = page.w * (page.tall ? .054 : .023);
    final first = page.row(0, stage + p);
    final end = first + page.h * .316 * (stage - 1 + p);
    page.layers.add((canvas) {
      final unit = math.min(page.w, page.h);
      final stroke = _line(_ink, unit * .005);
      canvas.drawLine(Offset(x, first), Offset(x, end), stroke);
      for (var i = 0; i < stage; i++) {
        final at = Offset(x, page.row(i, stage + p));
        canvas
          ..drawCircle(at, unit * .011, Paint()..color = _ink)
          ..drawCircle(at, unit * .005, Paint()..color = _white);
      }
      canvas.pointer(Offset(x, end + unit * .015), 0, unit * .018, _ink);
    });
  }
}
