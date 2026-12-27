part of "../traffic_jam.dart";

final _time = Signal.constant(30.0, debugLabel: "playhead in seconds");

extension on _Page {
  _Ring get graphRing => tall
      ? _Ring(Offset(.5 * w, .245 * h), math.min(.40 * w, .193 * h))
      : _Ring(Offset(.242 * w, .482 * h), math.min(.185 * w, .331 * h));

  Rect get plot => tall
      ? Rect.fromLTWH(.085 * w, h * .525, w * .83, h * .371)
      : Rect.fromLTWH(.514 * w, .13 * h, .426 * w, .687 * h);

  void graph(
    Traffic run,
    double seconds, {
    required bool all,
    double handle = 0,
  }) {
    final track = graphRing;
    final offset = rotation;
    final rect = plot;
    final x = rect.left + rect.width * seconds / 30;
    final center = Offset(x, rect.bottom + (tall ? .055 : .077) * h);
    final frame = run.at(seconds);
    final size = math.min(w * .054, h * .072);
    layers.add((canvas) {
      track
        ..road(canvas)
        ..cars(canvas, frame, offset, contrast: contrast);
      canvas
        ..arrow(
          rect.centerLeft.translate(-size * .65, 0),
          -math.pi / 2,
          size,
          _ink,
        )
        ..arrow(
          rect.bottomRight.translate(
            tall ? .036 * w : .018 * w,
            center.dy - rect.bottom,
          ),
          0,
          size * .9,
          _ink,
        );
    });
    final labelWidth = tall ? w * .17 : size * 1.14;
    final labelX = center.dx.clamp(
      labelWidth / 2 + 2,
      rect.right - labelWidth * .55,
    );
    words(
      "${seconds.round()} s",
      Offset(labelX, center.dy),
      labelWidth * (seconds < 9.5 ? .68 : 1),
    );
    widgets.add(
      Positioned.fromRect(
        rect: rect,
        child: _Plot(run, offset, seconds, all, handle),
      ),
    );
  }
}

void _history(_Page page) {
  final t = page.t;
  final rect = page.plot;
  if (page.stage == 0) {
    final ring = page.waveRing.toward(page.graphRing, _ease(t, 0, .58));
    final offset = page.rotation;
    final lift = _ease(t, .35, .97);
    final fade = 1 - _ease(t, 0, .28);
    final frame = _braked.at(27 * (1 - _ease(t, .4, 1)));
    page
      ..directions(ring, fade, fade)
      ..layers.add((canvas) {
        ring
          ..road(canvas)
          ..cars(canvas, frame, offset, contrast: page.contrast);
        if (lift == 0) return;
        final middle = Offset.lerp(ring.point(math.pi), rect.centerLeft, lift)!;
        final heading = math.pi * (1 + lift / 2);
        final length = _mix(_turn * ring.r, rect.height, lift);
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
          _line(_white, _mix(ring.r * .195, rect.height * .046, lift)),
        );
        for (var i = 0; i < Traffic.count; i++) {
          final f = ((frame.position(i) + offset) / Traffic.lap) % 1;
          canvas.drawCircle(
            unroll(f),
            rect.height * .009,
            Paint()..color = _speed(frame.velocity[i]),
          );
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
                ..clipRect(Rect.fromLTWH(0, 0, width, size.height))
                ..drawColor(_white, BlendMode.src)
                ..scale(size.width / 1000, size.height / 1000);
              for (final group in traces.take(widget.all ? 2 : 1)) {
                for (final MapEntry(key: color, value: path) in group.entries) {
                  final bold = !widget.all || color == _orange;
                  canvas.drawPath(
                    path,
                    _line(color, bold ? 8 : 4.2)..strokeCap = StrokeCap.round,
                  );
                }
              }
              if (widget.handle > 0) {
                canvas.drawRect(
                  Rect.fromLTRB(widget.time / 30 * 1000, 0, 1000, 1000),
                  Paint()..color = _white.withValues(alpha: .7),
                );
              }
            },
          ]),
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
