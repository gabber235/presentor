part of "../traffic_jam.dart";

final _even = Traffic(brake: false);
final _steady = Signal.constant(false, debugLabel: "without brake");

void _rewind(_Page page) {
  final time = page.ref.watch(_time);
  final steady = page.ref.watch(_steady);
  final reveal = _ease(page.t);
  page.background = page.evening;
  final track = page.graphRing(
    (steady ? _even : _braked).at(time),
    page.rotation,
  );
  final ring = page.tall
      ? _Ring(Offset(page.w / 2, page.h * .818), page.w * .286)
      : track;
  final center = ring.center;
  final r = ring.r;
  final choices = time <= 2;
  final paired = page.tall && time < 30;
  Offset hub(double shift) => paired
      ? center.translate(shift.sign * page.w * .238, 0)
      : center.translate(0, shift * r);
  final plot = page.plot;
  final x = plot.left + plot.width * time / 30;
  page.graph(steady ? _even : _braked, time, all: true, handle: reveal);
  if (choices) {
    page
      ..words("Let it run", hub(-.23), r * 1.1)
      ..words("Brake again", hub(.23), r * 1.36);
  } else {
    page.layers.add((canvas) {
      final color = _ink.withValues(alpha: reveal);
      final left = hub(time >= 30 ? 0 : -.14);
      for (final i in [0, 1]) {
        canvas.pointer(
          left.translate((i - 1) * r * .388, 0),
          math.pi / 2,
          r * .225,
          color,
        );
      }
      if (time < 30) {
        canvas.pointer(
          hub(.35).translate(r * .16, 0),
          -math.pi / 2,
          r * .17,
          color,
        );
      }
    });
  }
  page.widgets.addAll([
    IgnorePointer(
      child: CustomPaint(
        painter: _Art([
          (canvas) {
            final color = _ink.withValues(alpha: reveal);
            canvas
              ..drawLine(
                Offset(x, plot.top - 8),
                Offset(x, plot.bottom + 9),
                _line(color, math.max(2.0, plot.width * .006)),
              )
              ..drawCircle(
                Offset(x, plot.bottom + 9),
                math.max(8.0, plot.width * .028),
                Paint()..color = color,
              );
          },
        ]),
      ),
    ),
    _Panel(page.show, plot, ring, time, choices: choices, paired: paired),
  ]);
}

class _Panel extends StatefulWidget {
  const _Panel(
    this.show,
    this.plot,
    this.ring,
    this.time, {
    required this.choices,
    required this.paired,
  });
  final bool paired;
  final Presentor? show;
  final Rect plot;
  final _Ring ring;
  final double time;
  final bool choices;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  ScriptHandle? playback;
  bool focused = false;

  @override
  void dispose() {
    playback?.cancel();
    super.dispose();
  }

  void seek(double value) {
    playback?.cancel();
    widget.show?.scripts.play(
      act((tx) {
        tx.set(_time, value.clamp(0.0, 30.0));
        return nothing;
      }),
    );
  }

  void run({bool steady = false}) {
    playback?.cancel();
    playback = widget.show?.scripts.play(
      act((tx) {
        if (steady) tx.set(_steady, true);
        final from = steady ? 0.0 : tx.read(_time);
        return _time(30, (30 - from).seconds, from: from, curve: Curves.linear);
      }),
    );
  }

  void replace() {
    final show = widget.show;
    if (show == null) return;
    final model = show.slides.indexWhere((slide) => slide.id == "model");
    if (model < 0) return;
    playback?.cancel();
    show.scripts.play(
      act((tx) {
        tx.resetRun();
        return nothing;
      }),
    );
    show.jumpTo(PresentationPosition(model, 1));
  }

  @override
  Widget build(BuildContext context) {
    final ring = widget.ring;
    final r = ring.r;
    final plot = widget.plot;
    final time = widget.time;
    final hit = plot.inflate(24);
    void scrub(Offset point) => seek((point.dx - 24) / plot.width * 30);
    String value(double seconds) =>
        "${seconds.clamp(0, 30).toStringAsFixed(1)} seconds";
    Widget action(String label, double shift, VoidCallback onTap) =>
        Positioned.fromRect(
          key: ValueKey(label),
          rect: Rect.fromCenter(
            center: widget.paired
                ? ring.center.translate(shift.sign * ring.center.dx * .476, 0)
                : ring.center.translate(0, shift * r),
            width: 1.55 * r,
            height: math.max(48, r * .46),
          ),
          child: SlideButton(
            label: label,
            onTap: onTap,
            focusBorder: _buttonBorder,
          ),
        );
    return Stack(
      children: [
        if (widget.choices) ...[
          action("Let it run", -.23, () => run(steady: true)),
          action("Brake again", .23, replace),
        ] else ...[
          action("Rewind to two seconds", time >= 30 ? 0 : -.14, () => seek(2)),
          if (time < 30) action("Resume this history", .35, run),
        ],
        Positioned.fromRect(
          key: const ValueKey("Seek"),
          rect: hit,
          child: Semantics(
            slider: true,
            label: "Elapsed time",
            value: value(time),
            increasedValue: value(time + 1),
            decreasedValue: value(time - 1),
            onIncrease: () => seek(time + 1),
            onDecrease: () => seek(time - 1),
            child: Focus(
              onFocusChange: (value) => setState(() => focused = value),
              onKeyEvent: (_, event) {
                if (event is KeyUpEvent) return KeyEventResult.ignored;
                switch (event.logicalKey) {
                  case LogicalKeyboardKey.arrowLeft:
                    seek(time - 1);
                  case LogicalKeyboardKey.arrowRight:
                    seek(time + 1);
                  case LogicalKeyboardKey.home:
                    seek(0);
                  case LogicalKeyboardKey.end:
                    seek(30);
                  default:
                    return KeyEventResult.ignored;
                }
                return KeyEventResult.handled;
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) => scrub(details.localPosition),
                  onHorizontalDragStart: (details) =>
                      scrub(details.localPosition),
                  onHorizontalDragUpdate: (details) =>
                      scrub(details.localPosition),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: focused
                          ? Border.all(color: _ink, width: 3)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
