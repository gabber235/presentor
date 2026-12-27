part of "../traffic_jam.dart";

final _braked = Traffic(brake: true);
final _rotation = Signal.constant(0.0, debugLabel: "starting distance");
final _exchange = Signal.constant(4.5, debugLabel: "first exchange");

extension _Run on ScriptTransaction {
  void resetRun({double rotation = 0}) {
    set(_rotation, rotation);
    set(_exchange, 4.5);
    set(_time, 30.0);
    set(_steady, false);
    set(_follow, -1);
    set(_waveClock, 27.0);
  }
}

Color _speed(double speed) => speed < 1.5
    ? _orange
    : speed < 6
    ? _lime
    : _ink;

extension on _Page {
  _Ring get model => tall
      ? _Ring(Offset(.5 * w, .445 * h + .61 * w), .61 * w, sun: .27)
      : _Ring(Offset(w / 2, h / 2), h * .423, sun: .27);
  double get rotation => ref.watch(_rotation);

  _Ring closeRoad(double angle, {required double sun, double tilt = 0}) {
    final radius = w * (tall ? 1.41 + tilt.abs() * .52 : .925);
    final aim = Offset(w / 2, h * (tall ? .561 : .55));
    return _Ring(
      aim - Offset(math.sin(tilt), -math.cos(tilt)) * radius,
      radius,
      turn: tilt - angle,
      sun: sun,
    );
  }

  _Ring brakeView(Fleet frame, double offset) => closeRoad(
    _turn * (frame.position(0) + offset) / Traffic.lap -
        .18 -
        (offset > Traffic.lap / 2 - 2 * Traffic.speed ? _turn : 0),
    sun: .32,
    tilt: tall ? -.81 : 0,
  );
}

extension on _Ring {
  void cars(
    Canvas canvas,
    Fleet frame,
    double offset, {
    required bool contrast,
    bool dot = true,
    double opacity = 1,
  }) {
    for (var i = 0; i < Traffic.count; i++) {
      final angle = _turn * (frame.position(i) + offset) / Traffic.lap;
      canvas.car(
        point(angle),
        angle + turn,
        r * _carScale,
        _speed(frame.velocity[i]),
        dot: dot && i == 0,
        stopped: frame.velocity[i] < .15,
        contrast: contrast,
        opacity: opacity,
      );
    }
  }
}

void _model(_Page page) {
  final t = page.t;
  final model = page.model;
  page.background = _noon;
  final at = page.tall ? page.title : model.center;
  final width = page.tall ? page.column : model.r * 1.35;
  if (page.stage == 0) {
    final reset = _ease(t);
    final ring = model.focus(page.experimentClose, 1 - reset);
    final start = page.ref.watch(_start);
    final prior = page.ref.watch(_phase);
    final angle = start < 0 ? 0.0 : (prior - start) * _turn;
    page
      ..words(
        page.tall ? "They\nstopped." : "They stopped.",
        page.stopTitle,
        page.stopWidth,
        opacity: 1 - _ease(t, 0, .32),
      )
      ..words("Your model", at, width, opacity: _ease(t, .65))
      ..layers.add((canvas) {
        ring.road(canvas);
        for (var i = 0; i < Traffic.count; i++) {
          final pose = _driver(i, angle, 1);
          final next =
              _turn * (i / Traffic.count + 2 * Traffic.speed / Traffic.lap);
          final distance = (next - pose.angle + math.pi) % _turn - math.pi;
          final a = pose.angle + distance * reset;
          canvas.car(
            ring.point(a),
            a + ring.turn,
            ring.r * _carScale,
            Color.lerp(pose.color, _ink, reset)!,
          );
        }
      });
    return;
  }
  if (page.stage == 1) {
    page
      ..layers.add((canvas) => model.infield(canvas, 1))
      ..words("Your model", at, width, opacity: 1 - _ease(t, 0, .45))
      ..words("Tap a car.", at, width, opacity: _ease(t, .45))
      ..widgets.add(
        _Pick(
          ring: model,
          crop: page.tall,
          phase: page.phase,
          choose: (distance) {
            page
              ..play(
                act((tx) {
                  tx.resetRun(rotation: distance - Traffic.speed * 2);
                  return nothing;
                }),
              )
              ..next();
          },
        ),
      );
    return;
  }
  final clock = math.min(2 + t * 2.5, page.ref.watch(_exchange));
  final frame = _braked.at(clock);
  final offset = page.rotation;
  final ring = model.focus(
    page.brakeView(frame, offset),
    _ease(t, 0, .45),
    target: _turn * (frame.position(0) + offset) / Traffic.lap,
  );
  final car = ring.point(_turn * (frame.position(0) + offset) / Traffic.lap);
  page
    ..layers.add((canvas) {
      ring
        ..road(canvas)
        ..cars(canvas, frame, offset, contrast: page.contrast);
      final a = _turn * (frame.position(0) + offset) / Traffic.lap;
      canvas.pointer(
        ring.point(a, .884),
        a + ring.turn + math.pi,
        ring.r * .038,
        _ink,
      );
    })
    ..button("Replay the brake", car, ring.r * .19, ring.r * .19, () {
      page.play(
        _exchange(
          4.5,
          2500.ms,
          from: 2,
          curve: Curves.linear,
        ).keyed("exchange"),
      );
    });
}

class _Pick extends StatefulWidget {
  const _Pick({
    required this.ring,
    required this.phase,
    required this.choose,
    required this.crop,
  });
  final bool crop;
  final _Ring ring;
  final double phase;
  final ValueChanged<double> choose;

  @override
  State<_Pick> createState() => _PickState();
}

class _PickState extends State<_Pick> {
  int? selected;
  double? frozen;
  Offset? origin;
  int initial = 0;

  double get distance =>
      (frozen ?? widget.phase) * Traffic.lap + 2 * Traffic.speed;
  double get pitch => math.max(54.0, widget.ring.r * _turn / Traffic.count);

  int nearest(Offset point) {
    final v = point - widget.ring.center;
    final angle = math.atan2(v.dx, -v.dy);
    return ((angle / _turn - distance / Traffic.lap) * Traffic.count).round() %
        Traffic.count;
  }

  void highlight(int? index) => setState(() {
    if (index == null) {
      frozen = null;
      origin = null;
    } else {
      frozen ??= widget.phase;
    }
    selected = index;
  });

  void confirm() {
    if (selected == null) return;
    widget.choose((distance + selected! * Traffic.spacing) % Traffic.lap);
  }

  @override
  Widget build(BuildContext context) {
    final ring = widget.ring;
    final at = distance;
    final focus = selected;
    void change(int step) =>
        highlight(((selected ?? 0) + step) % Traffic.count);
    return Semantics(
      label: "Choose a car to brake",
      value: "Car ${(focus ?? 0) + 1} of 22",
      increasedValue: "Car ${((focus ?? 0) + 1) % 22 + 1} of 22",
      decreasedValue: "Car ${((focus ?? 0) - 1) % 22 + 1} of 22",
      onIncrease: () => change(1),
      onDecrease: () => change(-1),
      onTap: () {
        highlight(focus ?? 0);
        confirm();
      },
      child: Focus(
        onFocusChange: (value) => highlight(value ? 0 : null),
        onKeyEvent: (_, event) {
          if (event is KeyUpEvent) return KeyEventResult.ignored;
          switch (event.logicalKey) {
            case LogicalKeyboardKey.arrowRight:
              change(1);
            case LogicalKeyboardKey.arrowLeft:
              change(-1);
            case LogicalKeyboardKey.enter || LogicalKeyboardKey.space:
              confirm();
            default:
              return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: GestureDetector(
          excludeFromSemantics: true,
          onTapDown: (details) {
            origin = details.localPosition;
            initial = nearest(origin!);
            highlight(initial);
          },
          onTapUp: (_) => confirm(),
          onPanStart: (details) {
            origin ??= details.localPosition;
            initial = nearest(origin!);
            highlight(initial);
          },
          onPanUpdate: (details) {
            final point = details.localPosition;
            highlight(
              ring.r * _turn / Traffic.count < 48 || widget.crop
                  ? (initial + ((point.dx - origin!.dx) / pitch).round()) %
                        Traffic.count
                  : nearest(point),
            );
          },
          onPanCancel: () => highlight(null),
          onPanEnd: (_) => confirm(),
          child: CustomPaint(
            painter: _Art(
              [
                (canvas) {
                  ring.road(canvas, field: 0);
                  for (var i = 0; i < Traffic.count; i++) {
                    final a = _turn * (at / Traffic.lap + i / Traffic.count);
                    canvas.car(
                      ring.point(a, i == focus ? 1.06 : 1),
                      a,
                      ring.r * (i == focus ? .0038 : _carScale),
                      _ink,
                      dot: i == focus,
                    );
                  }
                  if (focus == null ||
                      (ring.r * _turn / Traffic.count >= 48 && !widget.crop)) {
                    return;
                  }
                  final r = math.max(ring.r, 180.0);
                  final zoom = _Ring(ring.center.translate(0, r), r);
                  canvas
                    ..save()
                    ..clipRect(
                      Rect.fromCenter(
                        center: ring.center,
                        width: ring.r * 1.72,
                        height: 116,
                      ),
                    );
                  zoom.road(canvas);
                  for (var i = -2; i <= 2; i++) {
                    final a = i * pitch / r;
                    canvas.car(
                      zoom.point(a),
                      a,
                      i == 0 ? 1.16 : .92,
                      _ink,
                      dot: i == 0,
                    );
                  }
                  canvas.restore();
                },
              ],
              hit: (point) =>
                  ((point - ring.center).distance - ring.r).abs() <=
                  math.max(24.0, ring.r * .12),
            ),
          ),
        ),
      ),
    );
  }
}
