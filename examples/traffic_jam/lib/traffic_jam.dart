import "dart:math" as math;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";
import "package:traffic_jam/src/traffic.dart";

part "src/art.dart";
part "src/control.dart";
part "src/experiment.dart";
part "src/front.dart";
part "src/handoff.dart";
part "src/history.dart";
part "src/model.dart";
part "src/queue.dart";
part "src/rewind.dart";
part "src/wave.dart";

final _stage = Signal.constant(0, debugLabel: "story step");
final _progress = Signal.constant(0.0, debugLabel: "motion");
final _phase = Signal.constant(0.0, debugLabel: "road phase");
final _seat = Signal.constant(2, debugLabel: "windscreen");
final _ride = Signal.constant(0.0, debugLabel: "ride");

/// An interactive ring road. Give a driver a reason to brake, then take it back.
final trafficJamDeck = Deck(
  title: "A traffic jam with no cause?",
  designSize: null,
  credit: false,
  builder: (_, child) => TakeSignals(
    saved: [
      SavedSignal("control.replay", _controlReplay),
      SavedSignal("history.even", _steady),
      SavedSignal("history.time", _time),
      SavedSignal("wave.follow", _follow),
      SavedSignal("wave.clock", _waveClock),
      for (final (i, replay) in _replays.indexed) SavedSignal("row.$i", replay),
      SavedSignal("model.rotation", _rotation),
      SavedSignal("model.exchange", _exchange),
      SavedSignal("queue.seat", _seat),
      SavedSignal("queue.ride", _ride),
      SavedSignal("ring.lap", _lap),
      SavedSignal("experiment.start", _start),
    ],
    child: child,
  ),
  slides: [
    _Scene("queue", "The queue", _queue, [
      _Step(
        "windscreen",
        "You've been crawling along for ages. Finally you get to the front, and you look out to see what happened. There's nothing there.",
        16,
        500.ms,
      ),
    ], cycle: 6.seconds),
    _Scene("circuit", "A road with nowhere to hide", _circuit, [
      _Step(
        "japan",
        "How do you make sure there really is nothing in the way? A team in Japan tried a road that went round in a circle.",
        10,
        2600.ms,
      ),
      _Step(
        "distance",
        "Two hundred and thirty metres all the way round.",
        6,
        2500.ms,
      ),
    ]),
    _Scene("experiment", "The experiment", _experiment, [
      _Step("drivers", "They put twenty two drivers on it.", 5, 1800.ms),
      _Step(
        "speed",
        "Everyone had the same job. Try to hold thirty kilometres an hour.",
        7,
        620.ms,
      ),
      _Step(
        "standstill",
        "It went fine at first. Then some of them came to a standstill.",
        8,
        6200.ms,
      ),
    ], cycle: 27600.ms),
    _Scene(
      "model",
      "A road of your own",
      _model,
      [
        _Step("reset", "Let's try a little model.", 5, 1300.ms),
        _Step(
          "pick",
          "Give one driver a reason to brake. Pick anyone.",
          8,
          560.ms,
        ),
        _Step("brake", "Keep an eye on the driver just behind.", 6, 2500.ms),
      ],
      cycle: 27600.ms,
      cycleFrom: 1,
    ),
    _Scene("handoff", "Pass it back", _handoff, [
      _Step("first", "Our driver has sped up again.", 6, 1400.ms),
      _Step("behind", "But the next driver is still slowing down.", 5, 750.ms),
      _Step(
        "further",
        "Now look one place further back. It's passed to them.",
        6,
        750.ms,
      ),
    ]),
    _Scene("wave", "Two directions", _wave, [
      _Step("cars", "Watch the dot come out at the front.", 11, 9900.ms),
      _Step(
        "jam",
        "Now watch the back of the queue. A car joins, then another one behind it. The queue's moving the other way.",
        14,
        13.seconds,
      ),
    ]),
    _Scene("history", "Unroll the road", _history, [
      _Step("lap", "Here's one lap, stood on end.", 5, 1800.ms),
      _Step(
        "trace",
        "Each line is a car. The steeper it climbs, the faster it's going. That flat bit is a stop.",
        12,
        12.seconds,
      ),
      _Step(
        "all",
        "Follow the orange from left to right. Where does the next car stop?",
        9,
        7800.ms,
      ),
    ]),
    _Scene("rewind", "Take back the tap", _rewind, [
      _Step(
        "seek",
        "Go back to just before your tap. Now let them go round without it. Our identical little drivers can keep this up forever. Real people vary a little, even when they're trying very hard.",
        30,
        580.ms,
      ),
    ]),
    _Scene("control", "A second experiment", _control, [
      _Step(
        "one",
        "Another team tried something lovely. They had more than twenty vehicles going round a track.",
        8,
        1400.ms,
      ),
      _Step(
        "steady",
        "They let a controller adjust the speed of just one of them. In their tests that was enough to damp the wave.",
        11,
        9600.ms,
      ),
    ], cycle: 14.seconds),
    _Scene("front", "The front again", _front, [
      _Step(
        "post",
        "So what did you pass on the way out of that jam?",
        9,
        8300.ms,
      ),
      _Step(
        "wave",
        "A wave. By the time you looked back, someone else was in it.",
        6,
        850.ms,
      ),
    ]),
  ],
);

class _Step {
  const _Step(this.name, this.words, this.plan, this.length);

  final String name;
  final String words;
  final int plan;
  final Duration length;
}

class _Scene extends Slide {
  const _Scene(
    this.id,
    this.label,
    this.draw,
    this.steps, {
    this.cycle,
    this.cycleFrom = 0,
  });

  @override
  final String id;
  @override
  final String label;
  @override
  bool get hasFooter => false;
  @override
  bool get movesWhileWaiting => cycle != null;
  final void Function(_Page) draw;
  final List<_Step> steps;
  final Duration? cycle;
  final int cycleFrom;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    Script? lap;
    for (final (i, step) in steps.indexed) {
      yield ref.stage(step.name, (ref) sync* {
        ref
          ..plan(step.plan.seconds)
          ..say(step.words)
          ..set(_stage, i);
        if (i == cycleFrom && cycle != null) {
          lap = ref.loop(
            "lap",
            (ref) => [_phase(1, cycle!, from: 0, curve: Curves.linear)],
          );
          yield fork(lap!);
        } else if (lap != null && i == steps.length - 1) {
          ref.cancel(lap!);
        }
        yield ref.beat(
          step.name,
          step.length,
          (time) => _progress(1, time, from: 0, curve: Curves.linear),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ConsumerBuilder(
      builder: (context, ref) {
        final page = _Page(context, box.biggest, ref);
        draw(page);
        return ColoredBox(
          color: page.background,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _Art(page.layers)),
              ...page.widgets,
            ],
          ),
        );
      },
    ),
  );
}

class _Page {
  _Page(BuildContext context, Size size, this.ref)
    : w = size.width,
      h = size.height,
      show = Presentation.maybePresentorOf(context),
      contrast = MediaQuery.highContrastOf(context),
      stage = ref.watch(_stage),
      t = ref.watch(_progress);

  final WidgetRef ref;
  final Presentor? show;
  final double w;
  final double h;
  final bool contrast;
  final int stage;
  final double t;
  Color background = _sky;
  final layers = <void Function(Canvas)>[];
  final widgets = <Widget>[];

  bool get tall => h > w;
  double get phase => ref.watch(_phase);

  void play(Script script) => show?.scripts.play(script);
  void next() => show?.nextStage();

  void words(
    String text,
    Offset center,
    double width, {
    Color color = _ink,
    double leading = 1,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    widgets.add(
      Positioned(
        left: center.dx - width / 2,
        width: width,
        top: center.dy - h / 2,
        height: h,
        child: IgnorePointer(
          child: FittedBox(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                inherit: false,
                fontFamily: "LiberationSans",
                package: "traffic_jam",
                fontWeight: FontWeight.w700,
                fontSize: 100,
                height: leading,
                letterSpacing: -6,
                color: color.withValues(alpha: opacity),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void button(
    String label,
    Offset center,
    double width,
    double height,
    VoidCallback activate,
  ) {
    final x = math.max(48.0, width);
    final y = math.max(48.0, height);
    widgets.add(
      Positioned(
        key: ValueKey(label),
        left: (center.dx - x / 2).clamp(0, math.max(0, w - x)),
        top: (center.dy - y / 2).clamp(0, math.max(0, h - y)),
        width: x,
        height: y,
        child: _Control(label, activate),
      ),
    );
  }
}

class _Control extends StatefulWidget {
  const _Control(this.label, this.activate);
  final String label;
  final VoidCallback activate;

  @override
  State<_Control> createState() => _ControlState();
}

class _ControlState extends State<_Control> {
  bool focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    button: true,
    onTap: widget.activate,
    child: Focus(
      onFocusChange: (value) => setState(() => focused = value),
      onKeyEvent: (_, event) {
        if (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.space) {
          return KeyEventResult.ignored;
        }
        if (event is KeyDownEvent) widget.activate();
        return KeyEventResult.handled;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.activate,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: focused ? Border.all(color: _ink, width: 3) : null,
            ),
          ),
        ),
      ),
    ),
  );
}
