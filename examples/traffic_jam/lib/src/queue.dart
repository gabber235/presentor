part of "../traffic_jam.dart";

extension on _Page {
  _Ring get closeUp {
    final radius = w * 1.234;
    return _Ring(Offset(w * .469, h * (tall ? .62 : .685) + radius), radius);
  }

  void opening(_Ring ring, double ride, double drain, {double field = 0}) {
    final seat = ref.watch(_seat);
    final crawl = phase * _turn / 76;
    double travel(int index) =>
        math.pow(math.max(0.0, 1.5 * ride - .16 * (5 - index)), 2) * .43;
    final offset = travel(seat);
    layers.add((canvas) {
      ring.road(canvas, shift: crawl + offset, field: field);
      for (var i = 0; i < 6; i++) {
        final angle = (i - 2.445) * .15025 + travel(i) - offset;
        final color = ride * 1.5 < .16 * (5 - i) + .1
            ? _orange
            : ride * 1.5 < .16 * (5 - i) + .32
            ? _lime
            : _ink;
        canvas.car(
          ring.point(angle),
          angle,
          ring.r * .00258,
          color,
          opacity: 1 - drain,
          contrast: contrast,
        );
      }
    });
    words(
      tall ? "Where’s\nthe crash?" : "Where’s the crash?",
      Offset(w / 2, h * (tall ? .28 : .176)),
      w * .88,
      opacity: 1 - drain,
    );
  }
}

void _queue(_Page page) {
  final ring = page.closeUp;
  page.opening(ring, page.ref.watch(_ride), 0);
  for (var i = 0; i < 6; i++) {
    final seat = i;
    page.button(
      "Ride with car ${i + 1}",
      ring.point((i - 2.445) * .15025),
      page.w * .15,
      page.w * .104,
      () {
        page.play(
          act((tx) {
            tx.set(_seat, seat);
            return _ride(1, 3200.ms, from: 0, curve: Curves.linear);
          }).keyed("ride"),
        );
      },
    );
  }
}

final _lap = Signal.constant(1.0, debugLabel: "retrace");

extension on _Page {
  _Ring get circuit => tall
      ? _Ring(Offset(w * .5, h * .665), math.min(.435 * w, .275 * h))
      : _Ring(Offset(w * .705, h * .5), math.min(.238 * w, .421 * h));

  Offset get title =>
      tall ? Offset(.5 * w, .213 * h) : Offset(.223 * w, .5 * h);
  double get column => (tall ? .76 : .345) * w;
}

void _circuit(_Page page) {
  final ring = page.circuit;
  final t = page.t;
  if (page.stage == 0) {
    final lift = _ease(t, .21, .94);
    final ride = page.ref.watch(_ride);
    page
      ..opening(
        page.closeUp.toward(ring, lift),
        math.max(ride, _ease(t, 0, .62)),
        _ease(t, .22, .71),
        field: _ease(t, .54, .93),
      )
      ..words("Japan", page.title, page.column, opacity: _ease(t, .67));
    return;
  }
  final measured = _ease(t, 0, .28);
  final lap = math.min(t, page.ref.watch(_lap));
  page
    ..words(
      "Japan",
      page.title,
      page.column,
      opacity: math.max(0, 1 - 2 * measured),
    )
    ..words(
      "230 m",
      page.title,
      page.column,
      opacity: math.max(0, 2 * measured - 1),
    )
    ..layers.add((canvas) {
      ring.road(canvas);
      canvas
        ..drawArc(
          Rect.fromCircle(center: ring.center, radius: ring.r),
          -math.pi / 2,
          _turn * lap,
          false,
          _line(_blue, ring.r * .04),
        )
        ..drawCircle(
          ring.point(_turn * lap),
          ring.r * .068,
          Paint()..color = _blue,
        );
    })
    ..button(
      "Retrace the 230 metre circuit",
      ring.center,
      ring.r * 2.22,
      ring.r * 2.22,
      () {
        page.play(_lap(1, 2500.ms, from: 0, curve: Curves.linear).keyed("lap"));
      },
    );
}
