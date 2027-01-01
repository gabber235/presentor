part of "../traffic_jam.dart";

final _time = Signal.constant(30.0, debugLabel: "playhead in seconds");

extension on _Page {
  _Ring graphRing(Fleet frame, double offset) {
    if (!tall) {
      return _Ring(
        Offset(.236 * w, .49 * h),
        math.min(.20 * w, .39 * h),
        sun: .92,
      );
    }
    final radius = w * 1.24;
    return _Ring(
      Offset(.5 * w, .147 * h + radius),
      radius,
      turn: -(frame.position(0) + offset) * _turn / Traffic.lap,
      sun: .92,
    );
  }

  Color get evening => Color.lerp(_dusk, const Color(0xffedb8bb), .5)!;

  Rect get plot => tall
      ? Rect.fromLTWH(.067 * w, h * .30, w * .897, h * .371)
      : Rect.fromLTWH(.514 * w, .13 * h, .426 * w, .687 * h);

  void graph(
    Traffic run,
    double seconds, {
    required bool all,
    double handle = 0,
  }) {
    final offset = rotation;
    final rect = plot;
    final frame = run.at(seconds);
    final track = graphRing(frame, offset);
    final size = math.min(w * .054, h * .072);
    layers.add((canvas) {
      canvas.save();
      if (tall) canvas.clipRect(Rect.fromLTWH(0, 0, w, rect.top - h * .025));
      track
        ..road(canvas)
        ..cars(canvas, frame, offset, contrast: contrast);
      canvas
        ..restore()
        ..arrow(
          rect.centerLeft.translate(-size * .65, 0),
          -math.pi / 2,
          size,
          _ink,
        );
    });
    timeAxis(seconds);
    widgets.add(
      Positioned.fromRect(
        rect: rect,
        child: _Plot(run, offset, seconds, all, handle),
      ),
    );
  }

  void timeAxis(double seconds, {double opacity = 1}) {
    final rect = plot;
    final size = math.min(w * .054, h * .072);
    final x = rect.left + rect.width * seconds / 30;
    final center = Offset(x, rect.bottom + (tall ? .055 : .077) * h);
    final labelWidth = tall ? w * .17 : size * 1.14;
    final labelX = center.dx.clamp(
      labelWidth / 2 + 2,
      rect.right - labelWidth * (tall ? .83 : .74),
    );
    words(
      "${seconds.round()} s",
      Offset(labelX, center.dy),
      labelWidth * (seconds < 9.5 ? .68 : 1),
      opacity: opacity,
    );
    layers.add((canvas) {
      final tip = Offset(rect.right + (tall ? -.002 : .018) * w, center.dy);
      final ink = _ink.withValues(alpha: opacity);
      final start = labelX + labelWidth * .72;
      if (start < tip.dx - size) {
        canvas.drawLine(Offset(start, center.dy), tip, _line(ink, size * .095));
      }
      canvas.arrow(tip, 0, size * .9, ink);
    });
  }
}

void _history(_Page page) {
  final t = page.t;
  final rect = page.plot;
  page.background = page.stage == 0
      ? Color.lerp(_dusk, page.evening, t)!
      : page.evening;
  if (page.stage == 0) {
    final offset = page.rotation;
    final lift = _ease(t, page.tall ? .06 : .35, .97);
    final fade = 1 - _ease(t, 0, .28);
    final frame = _braked.at(27 * (1 - _ease(t, .4, 1)));
    final target = page.graphRing(frame, offset);
    final ring = page.waveRing.toward(
      _Ring(
        target.center,
        target.r,
        turn: target.turn + (page.tall ? _turn : 0),
        sun: target.sun,
      ),
      _ease(t, 0, .65),
    );
    final copy = page.tall ? page.waveRing : ring;
    page
      ..directions(ring, fade, fade)
      ..timeAxis(0, opacity: _ease(lift, .74))
      ..layers.add((canvas) {
        canvas.save();
        if (page.tall) {
          canvas.clipRect(
            Rect.fromLTWH(
              0,
              0,
              page.w,
              _mix(page.h, rect.top - page.h * .025, _ease(t, .19, .65)),
            ),
          );
        }
        ring
          ..road(canvas)
          ..cars(canvas, frame, offset, contrast: page.contrast);
        canvas.restore();
        if (lift == 0) return;
        canvas.drawRect(
          Rect.fromLTWH(
            rect.left,
            rect.top,
            rect.width * _ease(lift, .7),
            rect.height,
          ),
          Paint()..color = _white,
        );
        final middle = Offset.lerp(copy.point(math.pi), rect.centerLeft, lift)!;
        final heading = math.pi * (1 + lift / 2);
        final length = _mix(_turn * copy.r, rect.height, lift);
        Offset unroll(double fraction) {
          final delta = fraction - .5;
          final bend = math.pi * delta * (1 - lift);
          final chord =
              length * delta * (bend == 0 ? 1 : math.sin(bend) / bend);
          return middle + Offset.fromDirection(heading + bend, chord);
        }

        final road = Path();
        for (var i = 0; i <= 120; i++) {
          final p = unroll(i / 120);
          if (i == 0) {
            road.moveTo(p.dx, p.dy);
          } else {
            road.lineTo(p.dx, p.dy);
          }
        }
        canvas.drawPath(
          road,
          _line(_white, _mix(copy.r * .195, rect.height * .046, lift)),
        );
        for (var i = 0; i < Traffic.count; i++) {
          final f = ((frame.position(i) + offset) / Traffic.lap) % 1;
          final dot = unroll(f);
          if (i == 0) {
            canvas.car(
              dot,
              -math.pi / 2,
              rect.height * .0024 * lift,
              _ink,
              dot: true,
            );
          } else {
            canvas.drawCircle(
              dot,
              rect.height * .009,
              Paint()..color = _speed(frame.velocity[i]),
            );
          }
        }
        final size = math.min(page.w * .054, page.h * .072);
        canvas.arrow(
          unroll(.5).translate(-size * .65, 0),
          -math.pi / 2,
          size,
          _ink.withValues(alpha: lift),
        );
      });
  } else {
    page.graph(_braked, 30 * t, all: page.stage == 2);
  }
  if (page.stage < 2) {
    page.button(
      page.stage == 0 ? "Trace the white dot" : "Trace all 22 cars",
      rect.center,
      rect.width + 48,
      rect.height,
      page.next,
    );
  }
}

class _Plot extends StatefulWidget {
  const _Plot(this.run, this.rotation, this.time, this.all, this.handle);
  final Traffic run;
  final double rotation;
  final double time;
  final bool all;
  final double handle;

  @override
  State<_Plot> createState() => _PlotState();
}

class _PlotState extends State<_Plot> {
  late List<Map<Color, Path>> traces = _trace(widget.run, widget.rotation);

  @override
  void didUpdateWidget(_Plot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.run != oldWidget.run || widget.rotation != oldWidget.rotation) {
      traces = _trace(widget.run, widget.rotation);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final head = size.width * widget.time / 30;
      return Semantics(
        label: widget.run == _even
            ? "All 22 cars stay evenly spaced at 30 kilometres per hour."
            : widget.all
            ? "Clockwise distance against time for all 22 cars. Orange sections move down as different drivers stop."
            : "Clockwise distance against time for the chosen car.",
        child: CustomPaint(
          painter: _Art([
            (canvas) {
              final width = widget.handle > 0 ? size.width : head;
              canvas
                ..save()
                ..drawRect(Offset.zero & size, Paint()..color = _white)
                ..scale(size.width / 1000, size.height / 1000);
              for (final group in traces.take(widget.all ? 2 : 1)) {
                canvas.save();
                if (group != traces.first || !widget.all) {
                  canvas.clipRect(
                    Rect.fromLTWH(0, 0, width * 1000 / size.width, 1000),
                  );
                }
                for (final MapEntry(key: color, value: path) in group.entries) {
                  final bold = group == traces.first || color == _orange;
                  canvas.drawPath(
                    path,
                    _line(color, bold ? 8 : 4.2)..strokeCap = StrokeCap.round,
                  );
                }
                canvas.restore();
              }
              if (widget.handle > 0) {
                canvas.drawRect(
                  Rect.fromLTRB(widget.time / 30 * 1000, 0, 1000, 1000),
                  Paint()..color = _white.withValues(alpha: .7),
                );
              }
              canvas.restore();
              if (widget.all) return;
              double y(double t) =>
                  size.height *
                  (1 -
                      ((widget.run.at(t).position(0) + widget.rotation) /
                              Traffic.lap) %
                          1);
              final speed = widget.run.at(widget.time).velocity[0];
              final unit = size.width * .00255;
              final standstill = widget.time >= 21.5;
              if (standstill) {
                final position = Offset(size.width * 21.5 / 30, y(21.5));
                final shift = position.dy < size.height / 2 ? 1 : -1;
                final center = position.translate(0, shift * unit * 27);
                canvas
                  ..drawLine(position, center, _line(_orange, unit * 2))
                  ..car(center, 0, unit, _orange, dot: true, stopped: true);
              }
              final roof = Offset(head, y(widget.time));
              canvas
                ..drawCircle(roof, 7 * unit, Paint()..color = _ink)
                ..drawCircle(roof, 4 * unit, Paint()..color = _white);
              if (!standstill) {
                final center = Offset(
                  head.clamp(22 * unit, size.width - 22 * unit),
                  (roof.dy - unit * 25).clamp(
                    16 * unit,
                    size.height - 16 * unit,
                  ),
                );
                canvas.car(
                  center,
                  0,
                  unit,
                  _speed(speed),
                  dot: true,
                  stopped: speed < .15,
                );
              }
            },
          ], clip: false),
        ),
      );
    },
  );
}

List<Map<Color, Path>> _trace(Traffic run, double offset) {
  final groups = [<Color, Path>{}, <Color, Path>{}];
  final frames = [for (var step = 0; step <= 1500; step++) run.at(step / 50)];
  for (var i = 0; i < Traffic.count; i++) {
    Path? active;
    var last = 0.0;
    for (final (step, frame) in frames.indexed) {
      final x = step / 1.5;
      final distance = (frame.position(i) + offset) % Traffic.lap;
      final y = 1000 * (1 - distance / Traffic.lap);
      if (step > 0) {
        final group = groups[i == 0 ? 0 : 1];
        final path = group.putIfAbsent(_speed(frame.velocity[i]), Path.new);
        if (path != active) path.moveTo(x - 1 / 1.5, last);
        active = path;
        if (y > last + 500) {
          final seam = x - (1000 - y) / (last + 1000 - y) / 1.5;
          path
            ..lineTo(seam, 0)
            ..moveTo(seam, 1000);
        }
        path.lineTo(x, y);
      }
      last = y;
    }
  }
  return groups;
}
