part of "../traffic_jam.dart";

final _controlReplay = Signal.constant(1.0, debugLabel: "controller");

extension on _Page {
  Offset get automatic => Offset(w * .734, h * (tall ? .48 : .466));
  double get carScale => w * (tall ? .0045 : .00354);

  void trial(double time, double appear, {double leave = 0}) {
    final at = automatic;
    final scale = carScale;
    final phase = this.phase;
    final ready = _ease(time, 0, .065);
    final settling = _ease(time, 0, .3);
    final road = 42 * scale;
    final width = w * (tall ? .81 : .414);
    if (appear == 1) background = Color.lerp(_ink, _sky, leave)!;
    words(
      "One car.",
      Offset(tall ? w / 2 : .247 * w, h * (tall ? .76 : .8)),
      width,
      color: _white,
      opacity: appear * (1 - leave),
    );
    layers.add((canvas) {
      if (appear < 1) {
        canvas.drawColor(_ink.withValues(alpha: appear), BlendMode.srcOver);
      }
      if (appear == 0 || leave == 1) return;
      final opacity = appear * (1 - leave);
      if (time == 0) {
        canvas.fan(
          at,
          scale * 86,
          _blue.withValues(alpha: .65 * opacity),
          phase,
        );
      }
      canvas.drawRect(
        Rect.fromLTWH(0, at.dy - road / 2, w, road),
        Paint()..color = _blue.withValues(alpha: opacity),
      );
      final period = 10 * scale;
      final start = -period * ((phase * 10 + time * 84) % 1);
      for (var x = start; x < w; x += period) {
        canvas.drawLine(
          Offset(x, at.dy),
          Offset(x + period * .51, at.dy),
          _line(_sky.withValues(alpha: opacity), scale * .95),
        );
      }
      for (var i = -3; i <= 1; i++) {
        final auto = i == 0;
        final strength = auto
            ? 1 - _ease(time, 0, .18)
            : i > 0
            ? 1.0
            : 1 - .96 * _ease(time, -i * .05, 1);
        final oscillation = math.sin(time * 3 * _turn - i * 1.35) * strength;
        final offset = i < 0
            ? i * 58.5 - 23 + 12 * settling
            : i * 73.2 + 19 * settling;
        final car = at.translate((offset + oscillation * 5 * ready) * scale, 0);
        if (auto && leave > 0) continue;
        canvas.car(car, 0, scale, auto ? _white : _ink, opacity: opacity);
        if (ready == 0) continue;
        final color = (auto ? _ink : _white).withValues(alpha: ready * opacity);
        final pivot = car + Offset(-2, 4) * scale;
        canvas
          ..drawArc(
            Rect.fromCircle(center: pivot, radius: 8 * scale),
            -2.65,
            2.16,
            false,
            _line(color, scale * .85),
          )
          ..drawLine(
            pivot,
            pivot + Offset.fromDirection(-math.pi / 2 + oscillation, scale * 8),
            _line(color, scale * 1.5),
          )
          ..drawCircle(pivot, scale * 1.5, Paint()..color = color);
      }
    });
  }
}

void _control(_Page page) {
  final running = page.stage == 1;
  final time = running ? math.min(page.t, page.ref.watch(_controlReplay)) : 0.0;
  final appear = running ? 1.0 : _ease(page.t);
  if (appear < 1) {
    page.background = page.evening;
    page.graph(
      page.ref.watch(_steady) ? _even : _braked,
      page.ref.watch(_time),
      all: true,
      handle: 1,
    );
    final chart = page.widgets.toList();
    page.widgets.clear();
    page.widgets.add(
      Opacity(
        opacity: 1 - appear,
        child: Stack(fit: StackFit.expand, children: chart),
      ),
    );
  }
  page
    ..trial(time, appear)
    ..button(
      "Engage automatic speed control",
      page.automatic,
      page.carScale * 48,
      page.carScale * 32,
      () {
        if (!running) {
          page.next();
          return;
        }
        page.play(
          _controlReplay(
            1,
            9600.ms,
            from: 0,
            curve: Curves.linear,
          ).keyed("control"),
        );
      },
    );
}
