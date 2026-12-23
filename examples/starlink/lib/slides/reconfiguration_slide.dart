import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/reconfig_cast.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/sky/dips_chart.dart";
import "package:starlink/sky/laser_links.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/sky/title_planet.dart";
import "package:starlink/sounds.dart";

/// How much of the chart of the earlier studies has drawn, and how far its
/// four dips swell together.
final reconfigDips = Signal.constant(0.0, debugLabel: "rc_dips");
final reconfigDipsPulse = Signal.constant(0.0, debugLabel: "rc_dips_pulse");

/// How far the names of the chart's lines have moved from the lines' end
/// to their start, which they take while the chart stands at the left,
/// clear of the planet and the clock.
final reconfigNamesLeft = Signal.constant(0.0, debugLabel: "rc_names_left");

/// The chart of the earlier studies, back on the sky: its dips are what
/// the scene explains. Each dip swells as the clock's first sweep passes
/// its second.
final reconfigStudies = BoxActor(
  "earlier studies",
  Place.rect(_studiesFull),
  (context) => const _Studies(),
);

/// The seconds the title's planet has turned since it rose.
final reconfigPlanetTime = ClockSignal(debugLabel: "rc_planet_time");

/// The title's planet, risen in the bottom right corner of the sky. It
/// turns for as long as it is on stage, and every link on it lights up at
/// once, again and again ([planetFlash]).
final reconfigPlanet = BoxActor(
  "planet",
  const Place.rect(_planetUp),
  (context) => const _Planet(),
  // Just above the sky, behind everything else on it.
  order: SkyLayer.sky + 1,
  clocks: [reconfigPlanetTime],
  behaviour: (ref) sync* {
    ref.set(reconfigPlanetTime.speed, 1.0);
  },
);

/// How brightly every link on the planet flashes [seconds] after it began
/// to rise, from 0 to 1: once it has risen, up in a quarter of a second,
/// down in a good second, and again after a rest.
double planetFlash(double seconds) {
  const risen = 1.8;
  const up = 0.25;
  const down = 1.1;
  const rest = 1.6;
  if (seconds < risen) return 0;
  final since = (seconds - risen) % (up + down + rest);
  if (since < up) return Curves.easeOut.transform(since / up);
  if (since < up + down) {
    return 1 - Curves.easeInOut.transform((since - up) / down);
  }
  return 0;
}

/// The chart of the earlier studies with the room its title, names and
/// axis take around its plot, in the chart's own units: the names take
/// the room on the left once they move to the lines' start.
const _studiesRoom = Rect.fromLTRB(100, 130, 1780, 900);

/// Where that chart stands when its plot's top left corner is at [plot]
/// and it is drawn [scale] times as large.
Rect _studiesAt(Offset plot, double scale) => Rect.fromLTWH(
  plot.dx + (_studiesRoom.left - dipsPlot.left) * scale,
  plot.dy + (_studiesRoom.top - dipsPlot.top) * scale,
  _studiesRoom.width * scale,
  _studiesRoom.height * scale,
);

/// The chart filling the slide, and in the left of it once it makes room
/// for the planet and then the clock.
final _studiesFull = _studiesAt(const Offset(110, 300), 1.15);
final _studiesLeft = _studiesAt(const Offset(130, 310), 0.8);

/// The planet in its place, and below the slide, where it rises from.
const _planetUp = Rect.fromLTWH(0, 0, 1920, 1080);
const _planetRise = Offset(0, 760);

/// The point the stage shrinks towards as it pulls back, and how small it
/// gets.
const _pivot = Offset(1030, 435);
const _far = 0.92;

/// Where [point] of the stage at rest is once the stage has pulled back.
Offset _pulled(Offset point) =>
    _pivot + (point - _pivot) * _far - const Offset(0, 40);

final _farCard = Rect.fromPoints(
  _pulled(SkyStage.card.topLeft),
  _pulled(SkyStage.card.bottomRight),
);

/// The download queue in the card's main place.
final _main = RailPlace.ofBox(SkyStage.queue, 8);

/// The stage pulled back from the card to the sky: a little smaller and
/// higher, where it leaves to and comes back from.
final _pulledBack = Pose([
  satellite.at(_pulled(SkyStage.satellite)),
  skyCard.at(Place.rect(_farCard)),
  cardLabel.at(
    LabelPlace(_pulled(SkyStage.label), size: 26 * _far).on(_farCard),
  ),
  reconfigQueue.at(
    RailPlace(_pulled(_main.head), _main.pitch * _far).on(_farCard),
  ),
]);

/// The stage at rest with the download queue on its card, and the clock
/// beside the chart below it.
final _overChart = stageWide.and(
  Pose([
    cardLabel.at(stageWideHeading),
    reconfigQueue.at(_main.on(SkyStage.card)),
    reconfigClock.at(const Place.rect(ReconfigAt.clock)),
  ]),
);

/// The reconfiguration the scene stops at.
const _tick = 12.0;

/// The clock seconds a second of the talk shows in slow motion: twelve
/// times slower through the break, six times through the climb.
const _breakPace = 1 / 12;
const _climbPace = 1 / 6;

/// The clock seconds a second of the talk shows once the chart shows a
/// minute.
const _fast = 3.75;

/// A sender that keeps the queue full, on a rail that stays calm. Every
/// move plays a quarter faster than normal at the base rate, as in scene
/// 7; the link sends as fast as the tap allows, and nothing while the
/// connection is broken.
const _pushed = Flooding(tempo: 1.25, pressure: 0);

/// The hand crosses the four marks one second apart on the score's beeps.
class _MinuteSweep extends Curve {
  const _MinuteSweep();

  @override
  double transformInternal(double t) {
    final seconds = t * 5;
    const first = .675;
    const last = first + 3;
    if (seconds < first) {
      return 4 / 60 * math.pow(seconds / first, 15 * first / 4);
    }
    if (seconds <= last) return (4 + 15 * (seconds - first)) / 60;
    final remaining = (5 - seconds) / (5 - last);
    return 1 - 11 / 60 * math.pow(remaining, 15 * (5 - last) / 11);
  }
}

const _swept = reconfigSweepFrom + 60;
const _sweep = Gliding(
  _swept,
  Duration(milliseconds: 5000),
  curve: _MinuteSweep(),
);

/// How long after the chart of the earlier studies starts to fade the clock
/// starts to move, as the stage comes back.
const _clockDelay = Duration(milliseconds: 900);

/// The clock runs up to the tick from rest, after the stage has begun to
/// come back, and slows to a crawl through the break, stopping before the
/// connection is back.
const _hit = _tick - 0.1;
const _halt = _tick + 0.04;
const _crawl = 2 * (_halt - _hit) / _breakPace;
const _toTheTick = Gliding(
  _hit,
  Duration(milliseconds: 4500),
  curve: Interval(
    2100 / 4500,
    1,
    curve: Hermite(0, _breakPace * 2.4 / (_hit - _swept)),
  ),
);

/// From rest, time picks up to six times slower through the climb, then
/// eases to a stop with the new level drawn out after it.
const _quick = _tick + 0.1;
const _climbed = _tick + reconfigurationRecovery;
const _settled = _tick + 1;
const _outOfTheBreak = Gliding(
  _quick,
  Duration(milliseconds: 700),
  curve: Hermite(0, _climbPace * 0.7 / (_quick - _halt)),
);
final _climbing = _paced(_climbed - _quick, _climbPace);
const _settling = Duration(seconds: 2);

/// The clock's way from [_quick] to [_settled]: evenly through the climb,
/// then slowing to a stop.
class _ClimbAndSettle extends Curve {
  const _ClimbAndSettle();

  static const _slowing = Hermite(_climbPace * 2 / (_settled - _climbed), 0);

  @override
  double transformInternal(double t) {
    final climb =
        _climbing.inMicroseconds / (_climbing + _settling).inMicroseconds;
    const climbed = (_climbed - _quick) / (_settled - _quick);
    if (t < climb) return climbed * t / climb;
    return climbed +
        (1 - climbed) * _slowing.transform((t - climb) / (1 - climb));
  }
}

/// Scene 10: every 15 seconds Starlink's clock takes the earned tap away
/// again, whether the satellite changes or not (§4.4, Figure 9), which
/// explains the dips earlier studies saw.
///
/// It plays on the stage as scene 9 leaves it: the stage pulls back with
/// scene 9's queue to the sky for the chart of the earlier studies, the
/// planet and the clock, and comes back with the download queue full
/// behind scene 7's wide tap ([reconfigQueue]) for the reconfiguration
/// itself. It ends on that queue at rest, the clock beside the chart of a
/// minute.
///
/// The clock is the dial's: every step names the course the clock takes
/// and waits for the second the step is about.
class ReconfigurationSlide extends Slide {
  const ReconfigurationSlide();

  @override
  String get id => "ReconfigurationSlide";

  @override
  String get label => "Every 15 seconds, start over";

  /// Its queue and its planet play on between clicks while the presenter
  /// talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    final queue = reconfigQueue;
    double now() => ref.read(reconfigTime);
    yield* ref.stage("dips", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "Remember those dips from the earlier studies? Every 15 seconds, the speed fell off a cliff. We haven't explained those yet.",
      );

      yield* ref.beat(
        "show_dips",
        3300.ms,
        (time) => [
          [
            sky,
            cornerChart,
            questionRow,
          ].leaveOthers(duration: time * (18 / 33)),
          _pulledBack(time * (18 / 33)),
          reconfigStudies.fadeIn(duration: time * (18 / 33)),
          reconfigDips(
            1,
            time * (24 / 33),
            curve: Curves.easeInOut,
          ).delayed(time * (9 / 33)),
        ].all(),
        marks: {
          "fastest": 9 / 33,
          "dips": 11 / 33,
          "twelve": 1643 / 3300,
          "twenty_seven": 2030 / 3300,
          "forty_two": 2389 / 3300,
          "fifty_seven": 2922 / 3300,
        },
        sounds: [
          Sounds.whoosh.at("fastest"),
          Sounds.draw.at("dips"),
          for (final mark in [
            "twelve",
            "twenty_seven",
            "forty_two",
            "fifty_seven",
          ])
            Sounds.dip.at(mark),
        ],
      );
      // The four dips swell together as the cliff is named.
      yield* ref.beat(
        "pulse",
        1350.ms,
        (time) => [
          reconfigDipsPulse(1, time * (1 / 3), curve: Curves.easeOut),
          reconfigDipsPulse(0, time * (2 / 3), curve: Curves.easeInOut),
        ].sequence(),
        marks: {"peak": 1 / 3},
        sounds: [Sounds.pulse.at("peak")],
      );
    });

    yield* ref.stage("reconfigures", (ref) sync* {
      ref.plan(const Duration(seconds: 11));
      ref.say(
        "Here's why. Every 15 seconds, Starlink reconfigures its entire network. All over the world, at the exact same moment.",
      );
      yield ref(
        Beat(
          "links_flash",
          300.ms,
          Choreographer.wait,
          marks: const {"lit": .7},
          sounds: [Sounds.pulse.at("lit")],
        ).delayed(1800.ms),
      );

      yield* ref(
        [
          Beat(
            "move_studies",
            1400.ms,
            (time) => reconfigStudies.to(Place.rect(_studiesLeft), time),
            marks: const {"fastest": .5},
            sounds: [Sounds.whoosh.at("fastest")],
          ),
          reconfigNamesLeft(1, 800.ms, curve: Curves.easeInOut).delayed(300.ms),
          reconfigPlanet.slideIn(
            const Place.rect(_planetUp),
            1800.ms,
            offset: _planetRise,
          ),
        ].all(),
      );
    });

    yield* ref.stage("clock", (ref) sync* {
      ref.plan(const Duration(seconds: 8));
      ref.say("Always at 12, 27, 42, and 57 seconds past the minute.");

      // The planet sinks as the clock comes in where it stood; the hand
      // sweeps one minute, lighting each mark, its second and its dip on the
      // chart as it passes.
      ref
        ..set(reconfigFlashSpan, 4.0)
        ..set(reconfigCourse, _sweep);
      yield cueReconfigurations(ref, times: 4, sound: Sounds.tick);
      yield* ref(
        [
          reconfigPlanet.leave(duration: 1400.ms),
          reconfigPlanet.to(
            const Place.rect(_planetUp).shift(_planetRise),
            1400.ms,
          ),
          [
            reconfigClock.to(
              const Place.rect(ReconfigAt.clockSeed),
              Duration.zero,
            ),
            [
              reconfigClock.fadeIn(
                duration: 1000.ms,
                curve: Curves.easeOutCubic,
              ),
              Beat(
                "clock_in",
                1.seconds,
                (time) => reconfigClock.to(
                  const Place.rect(ReconfigAt.clockIn),
                  time,
                  curve: Curves.easeOutBack,
                ),
                marks: const {"fastest": .1},
                sounds: [Sounds.whoosh.at("fastest")],
              ),
            ].all(),
          ].sequence().delayed(400.ms),
        ].all(),
      );
      yield* ref.waitUntil(() => reconfigClockShows(ref, _swept));
    });

    yield* ref.stage("drop_out", (ref) sync* {
      ref.plan(const Duration(seconds: 17));
      ref.say(
        "So say we've got our wide tap. The clock hits 12 seconds, and the connection just drops out for about 50 milliseconds.",
      );

      // The download queue comes back full: out of sight, the sender has
      // kept it full and earned scene 7's wide tap.
      queue.fill(ref, queue.stage.capacity);
      ref
        ..set(reconfigTap.shown, 1.0)
        ..set(reconfigTap.label, 1.0)
        ..set(reconfigTap.rate, reconfiguredLink.levelOf(-1))
        ..set(queue.traffic, _pushed)
        ..set(reconfigFlashSpan, 0.25)
        ..set(reconfigCourse, _toTheTick);
      yield* ref(_pulledBack(Duration.zero));
      // The chart of the earlier studies fades out first; a moment later the
      // clock moves down beside the new chart, while the stage fades in
      // slowly behind it.
      yield* ref(
        [
          reconfigStudies.leave(duration: 700.ms, curve: Curves.easeIn),
          [
            satellite.fadeIn(duration: 2600.ms),
            skyCard.fadeIn(duration: 2600.ms),
            cardLabel.fadeIn(duration: Duration.zero),
            queue.fadeIn(duration: Duration.zero),
            Beat(
              "move_clock",
              1800.ms,
              _overChart.call,
              marks: const {"crossing": .5},
              sounds: [Sounds.turn.at("crossing")],
            ),
            Beat(
              "show_chart",
              900.ms,
              (time) => reconfigChart.slideIn(
                Place.rect(reconfigChartBox),
                time,
                offset: const Offset(0, 30),
                curve: Curves.easeOut,
              ),
              marks: const {"fastest": .4},
              sounds: [Sounds.swish.at("fastest")],
            ).delayed(1100.ms),
          ].all().delayed(_clockDelay),
        ].all(),
      );
      yield cueReconfigurations(ref, times: 1, sound: Sounds.glitch);
      yield* ref.waitUntil(() => reconfigClockShows(ref, _hit));
      yield* ref.beat(
        "clock_slows",
        3360.ms,
        (time) => reconfigClockGlide(
          ref,
          Gliding(
            _halt,
            time,
            curve: const Hermite(_breakPace * _crawl / (_halt - _hit), 0),
          ),
        ),
      );
      yield* ref.beat(
        "show_break",
        500.ms,
        (time) => reconfigBreakNote(1, time, curve: Curves.easeOut),
        marks: const {"lands": .3},
        sounds: [Sounds.pop.at("lands")],
      );
    });

    yield* ref.stage("new_level", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "And when it comes back, it's at a different level, often a quarter of the top speed higher or lower than before.",
      );

      ref.set(reconfigCourse, _outOfTheBreak);
      yield* ref.beat(
        "hide_break",
        400.ms,
        (time) => reconfigBreakNote(0, time),
      );
      yield* ref.waitUntil(() => reconfigClockShows(ref, _quick));
      yield* ref.beat(
        "rate_returns",
        _climbing + _settling,
        (time) => reconfigClockGlide(
          ref,
          Gliding(_settled, time, curve: const _ClimbAndSettle()),
        ),
        sounds: const [Sounds.open],
      );
      yield* ref.beat(
        "bracket",
        800.ms,
        (time) => reconfigBracket(1, time, curve: Curves.easeInOut),
        marks: const {"lit": .5},
        sounds: [Sounds.click.at("lit")],
      );
    });

    yield* ref.stage("either_way", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "And this happens whether you switch satellites or not. It looks exactly the same either way.",
      );

      yield* ref.beat(
        "hide_bracket",
        400.ms,
        (time) => reconfigBracket(0, time, curve: Curves.easeInOut),
      );
      yield* ref.beat(
        "relabel",
        600.ms,
        (time) => reconfigRelabel(1, time, curve: Curves.easeInOut),
        marks: const {"lit": .75},
        sounds: [Sounds.click.at("lit")],
      );
      yield* ref.beat(
        "compare",
        2200.ms,
        (time) => reconfigSame(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .12},
        sounds: [Sounds.draw.at("starts")],
      );
    });

    yield* ref.stage("first_answer", (ref) sync* {
      ref.plan(const Duration(seconds: 14));
      ref.say(
        "So those are the dips. Four times a minute, you lose the tap you worked for. And that answers our first question.",
      );

      yield* ref.beat(
        "clear_comparison",
        500.ms,
        (time) => [
          reconfigSameGone(1, time, curve: Curves.easeInOut),
          reconfigRelabel(0, time, curve: Curves.easeInOut),
        ].all(),
      );
      yield* ref.beat(
        "zoom",
        2200.ms,
        (time) => reconfigZoom(1, time, curve: Curves.easeInOutCubic),
        marks: const {"fastest": .6},
        sounds: [Sounds.whoosh.at("fastest")],
      );
      // From rest the clock picks up evenly to its fast pace in a second and
      // a half, and runs on at it while the question is ticked off. The tick
      // at second 12 is long past by then, so the longer flash that suits
      // the faster clock does not light it up again.
      yield* ref.beat(
        "clock_picks_up",
        1500.ms,
        (time) => reconfigClockGlide(
          ref,
          Gliding(now() + _fast * 1.5 / 2, time, curve: const Hermite(0, 2)),
        ),
      );
      final running = Gliding(
        now() + _fast * 4.9,
        4900.ms,
        curve: Curves.linear,
      );
      ref
        ..set(reconfigCourse, running)
        ..set(reconfigFlashSpan, 2.5);
      yield cueReconfigurations(ref, times: 1, sound: Sounds.tick);
      yield* ref.waitFor(4.seconds);
      yield* ref.beat(
        "check_answer",
        900.ms,
        (time) => questionAnswered(1, time, curve: Curves.easeInOut),
        marks: const {"ticked": .65},
        sounds: [Sounds.check.at("ticked")],
      );
      yield* ref.waitUntil(() => reconfigClockShows(ref, running.second));

      // The first part of the talk comes to rest: the clock slows to a stop
      // on a settled level, and the queue stops full after its last round.
      ref.set(queue.traffic, const Resting());
      final stop = _settledAfter(now() + _fast);
      yield* ref.beat(
        "clock_stops",
        _paced(2 * (stop - now()), _fast),
        (time) => reconfigClockGlide(
          ref,
          Gliding(stop, time, curve: const Hermite(2, 0)),
        ),
      );
      yield* ref.waitUntil(() => queue.isFull(ref));
    });
  }
}

/// The first moment at or after clock second [at] with the rate settled,
/// well clear of a reconfiguration's lead and climb.
double _settledAfter(double at) {
  final since = at - ReconfiguredLink.tickOf(ReconfiguredLink.intervalAt(at));
  if (since < 1.5) return at + 1.5 - since;
  if (since > reconfigurationInterval - 1) {
    return at + reconfigurationInterval - since + 1.5;
  }
  return at;
}

/// How long [seconds] on the clock take at [pace] clock seconds a second.
Duration _paced(double seconds, double pace) =>
    Duration(microseconds: (seconds / pace * 1e6).round());

class _Studies extends ConsumerWidget {
  const _Studies();

  @override
  Widget build(BuildContext context, WidgetRef ref) => CustomPaint(
    painter: _StudiesPainter(
      look: SkyLook.of(context),
      text: context.slide.caption.copyWith(fontWeight: FontWeight.w700),
      drawn: ref.watch(reconfigDips),
      pulse: ref.watch(reconfigDipsPulse),
      namesLeft: ref.watch(reconfigNamesLeft),
      clock: ref.watch(reconfigTime),
    ),
  );
}

class _StudiesPainter extends CustomPainter {
  _StudiesPainter({
    required this.look,
    required this.text,
    required this.drawn,
    required this.pulse,
    required this.namesLeft,
    required this.clock,
  });

  final SkyLook look;
  final TextStyle text;
  final double drawn;
  final double pulse;
  final double namesLeft;
  final double clock;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _studiesRoom.width)
      ..translate(-_studiesRoom.left, -_studiesRoom.top)
      ..drawDipsChart(
        look: look,
        text: text,
        draw: drawn,
        title: (drawn * 12).clamp(0.0, 1.0),
        pulseOf: _pulse,
        namesLeft: namesLeft,
      )
      ..restore();
  }

  /// How far the dip at second [mark] swells: with all of them together,
  /// and for four clock seconds after the hand's first sweep passes it.
  double _pulse(int mark) {
    final since = clock - (mark - 60);
    final passed = since >= 0 && since < 4 ? 1 - since / 4 : 0.0;
    return math.max(pulse, Curves.easeOut.transform(passed));
  }

  @override
  bool shouldRepaint(_StudiesPainter old) =>
      old.look != look ||
      old.text != text ||
      old.drawn != drawn ||
      old.pulse != pulse ||
      old.namesLeft != namesLeft ||
      old.clock != clock;
}

class _Planet extends ConsumerWidget {
  const _Planet();

  @override
  Widget build(BuildContext context, WidgetRef ref) => CustomPaint(
    painter: _PlanetPainter(
      look: SkyLook.of(context),
      time: ref.watch(reconfigPlanetTime),
    ),
  );
}

/// The title's planet, scaled about the bottom right corner of its box,
/// with every laser link and every satellite lit by [planetFlash].
class _PlanetPainter extends CustomPainter {
  _PlanetPainter({required this.look, required this.time});

  final SkyLook look;
  final double time;

  static const _scale = 0.85;

  @override
  void paint(Canvas canvas, Size size) {
    final anchor = skyCanvas.bottomRight(Offset.zero);
    canvas
      ..save()
      ..scale(size.width / skyCanvas.width)
      ..translate(anchor.dx, anchor.dy)
      ..scale(_scale)
      ..translate(-anchor.dx, -anchor.dy);
    // Only the part of the world that shows in the box is drawn.
    final visible = Rect.fromLTRB(
      anchor.dx - anchor.dx / _scale,
      anchor.dy - anchor.dy / _scale,
      skyCanvas.width,
      skyCanvas.height,
    );
    TitlePlanetPainter(time: time, look: look).drawWorld(canvas, visible);
    canvas
      ..drawLinkFlash(
        [for (final (a, b) in lasersAt(time)) (a.position, b.position)],
        [for (final satellite in linkableAt(time)) satellite.position],
        look,
        planetFlash(time),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PlanetPainter old) =>
      old.look != look || old.time != time;
}
