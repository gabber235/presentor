import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/queue/corner_chart.dart";
import "package:starlink/queue/one_second.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/queue/queue_view.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/slides/timestamp_slide.dart";
import "package:starlink/sounds.dart";

/// How far scene 5's picture has left, linear from 0 to 1, while its box
/// glides to where the stage's small card comes in.
final fullSpeedArrive = Signal.constant(0.0, debugLabel: "full_speed_arrive");

/// How much of the dashed sent line and of the expected line is drawn.
final fullSpeedSent = Signal.constant(0.0, debugLabel: "full_speed_sent");
final fullSpeedExpected = Signal.constant(
  0.0,
  debugLabel: "full_speed_expected",
);

/// The playback, in milliseconds of send time: how far the queue and
/// every line of the chart have come.
final fullSpeedPlay = Signal.constant(0.0, debugLabel: "full_speed_play");

/// How strongly the delay and loss lines show, from 0 to 1.
final fullSpeedSpike = Signal.constant(0.0, debugLabel: "full_speed_spike");

/// The three markers, each linear from 0 to 1 as it pops in.
final fullSpeedMarks = [
  for (final mark in OneSecondMark.values)
    Signal.constant(0.0, debugLabel: "full_speed_mark_${mark.number}"),
];

/// How much of a normal link's delay and loss is drawn, and how strongly
/// the normal link shows once Starlink's lines draw over it.
final fullSpeedNormal = Signal.constant(0.0, debugLabel: "full_speed_normal");
final fullSpeedGhost = Signal.constant(1.0, debugLabel: "full_speed_ghost");

/// How much the chart's line labels and time ticks show; they go before
/// the chart tucks into the corner.
final fullSpeedLabels = Signal.constant(1.0, debugLabel: "full_speed_labels");

/// The measured second replayed on the stage's small card: the track of
/// slots with the head, and the packets riding through as far as
/// [fullSpeedPlay] has come. While the satellite shows a router, it plays
/// a normal wired link filling up instead.
final fullSpeedReplay = LayerActor(
  "replay",
  (context) => const _Replay(),
  parent: skyCard,
);

/// The one second chart: full below the small card while the second
/// plays, then tucked into the corner, where the stage's thumbnail takes
/// over from it when the scene ends.
final fullSpeedChart = BoxActor(
  "one second chart",
  Place.rect(_chartBox),
  (context) => const _Chart(),
);

/// The send time from which the queue drains: the last stretch of the
/// playback, in step with the chart's end ramp.
const _drainFrom = oneSecond - 40;

/// The share of [fullSpeedArrive] after which scene 5's box lies where the
/// small card comes in.
const _boxLands = 0.75;

/// The share of a normal link's lines drawn by the time its queue is full.
const _wiredFill = 0.6;

/// Scene 6: one second at full speed. The paper's 500 Mbps downlink test
/// plays in slow motion, stopping at the three things the next scenes
/// explain, then shrinks into the corner chart they tick off.
///
/// It brings the shared stage on: the satellite, the small card and the
/// sky come in over scene 5's picture and stay for the scenes after it.
class FullSpeedSlide extends Slide {
  const FullSpeedSlide();

  @override
  String get id => "FullSpeedSlide";

  @override
  String get label => "One second at full speed";

  /// Its loops play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("full_speed", (ref) sync* {
      ref.plan(const Duration(seconds: 9));
      ref.say(
        "So, first question: what happens inside the queue? To find out, we send 500 megabits per second down to the dish, for one second. That's way more than it can carry.",
      );
      // Scene 4's questions are up, whichever way the talk got here.
      for (final drop in questionDrops) {
        ref.set(drop, 1.0);
      }
      ref.set(questionSettle, 1.0);
      ref.set(skyClock.speed, 1.0);
      // The stage comes in on a normal wired link: a router on a cable,
      // which turns into Starlink's satellite once its own second plays.
      ref.set(satellite.wired, 1.0);
      // The questions move onto the stage, where the sky will not cover
      // them. What stands in the card shows once the card comes in.
      yield* ref(
        [
          questionRow.fadeIn(duration: Duration.zero),
          cardLabel.fadeIn(duration: Duration.zero),
          fullSpeedReplay.fadeIn(duration: Duration.zero),
        ].all(),
      );

      // The first question lights up and settles into its open card while
      // the other two step aside; then scene 5's picture leaves, the
      // satellite and the chart come in once it has, and the card comes in
      // on the box once that has turned into it.
      yield* ref(
        [
          [
            Beat(
              "light_question",
              600.ms,
              (time) => questionLight(1, time, curve: Curves.easeOut),
              marks: const {"lit": .3},
              sounds: [Sounds.click.at("lit")],
            ),
            questionLight(0, 1600.ms, curve: Curves.easeInOut),
          ].sequence(),
          Beat(
            "clear_questions",
            800.ms,
            (time) => questionLeave(1, time, curve: Curves.easeInOut),
          ),
          questionDock(1, 1600.ms, curve: Curves.linear).delayed(900.ms),
          Beat(
            "arrive",
            2200.ms,
            (time) => [
              fullSpeedArrive(1, time, curve: Curves.linear),
              satellite
                  .fadeIn(duration: time * .45, curve: Curves.linear)
                  .delayed(time * .35),
              fullSpeedChart
                  .fadeIn(duration: time * .6, curve: Curves.linear)
                  .delayed(time * .4),
              skyCard
                  .fadeIn(duration: time * .25, curve: Curves.linear)
                  .delayed(time * _boxLands),
            ].all(),
            marks: const {"fastest": .1},
            sounds: [Sounds.whoosh.at("fastest")],
          ).delayed(2300.ms),
        ].all(),
      );
      yield* ref(sky.fadeIn(duration: Duration.zero));
      // Scene 5's stream ran on while its picture left.
      ref.set(probeTime.speed, 0.0);
      yield* ref.beat(
        "send",
        1100.ms,
        (time) => fullSpeedSent(1, time, curve: Curves.easeInOut),
        marks: const {"fastest": .55},
        sounds: [Sounds.swish.at("fastest")],
      );
    });

    yield* ref.stage("wired_link", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say(
        "First, here's what that does on a normal wired link. The rate that comes out levels off right away, at the link's limit. The queue fills up, so the delay rises once and then holds steady. And whatever doesn't fit gets dropped, at a steady rate.",
      );

      // The flat line draws; the router's queue then fills as the delay line
      // rises, and holds.
      yield* ref.beat(
        "rate_limit",
        1100.ms,
        (time) => fullSpeedExpected(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .25},
        sounds: [Sounds.draw.at("starts")],
      );
      yield* ref.beat(
        "fill_queue",
        2600.ms,
        (time) => fullSpeedNormal(1, time, curve: Curves.easeInOut),
        marks: const {"starts": .2},
        sounds: [Sounds.fill.at("starts")],
      );
    });

    yield* ref.stage("climb", (ref) sync* {
      ref.plan(const Duration(seconds: 7));
      ref.say(
        "Now here's what happens on Starlink. The rate that comes out doesn't level off. It keeps climbing, for almost half a second.",
      );

      // The router flips back into the satellite and the wired queue fades,
      // leaving Starlink's empty queue for its own second.
      yield* ref.beat(
        "switch_link",
        900.ms,
        (time) => [
          fullSpeedGhost(0, time * (7 / 9), curve: Curves.easeInOut),
          satellite.wired(0, time, curve: Curves.easeInOut),
        ].all(),
        marks: const {"linked": .4},
        sounds: [Sounds.connect.at("linked")],
      );
      // Delay and loss play along faintly, so time only ever runs forward.
      yield* ref.beat(
        "rate_climb",
        4500.ms,
        (time) => [
          fullSpeedPlay(450, time, curve: Curves.easeInOutSine),
          fullSpeedSpike(0.25, time * (6 / 45), curve: Curves.easeInOut),
        ].all(),
        sounds: const [Sounds.rise],
      );
      yield* ref.beat(
        "mark_climb",
        500.ms,
        (time) => fullSpeedMarks[0](1, time, curve: Curves.linear),
        marks: const {"lands": .35},
        sounds: [Sounds.pop.at("lands")],
      );
    });

    yield* ref.stage("delay_and_loss", (ref) sync* {
      ref.plan(const Duration(seconds: 6));
      ref.say(
        "Meanwhile, delay and loss both shoot up. Then the loss falls back down, but the delay stays high.",
      );

      yield* ref.beat(
        "spike",
        700.ms,
        (time) => fullSpeedSpike(1, time, curve: Curves.easeInOut),
        marks: const {"lands": .5},
        sounds: [Sounds.impact.at("lands")],
      );
      yield* ref.beat(
        "mark_spike",
        500.ms,
        (time) => fullSpeedMarks[1](1, time, curve: Curves.linear),
        marks: const {"lands": .35},
        sounds: [Sounds.pop.at("lands")],
      );
      yield* ref.beat(
        "recovery",
        2500.ms,
        (time) => fullSpeedPlay(900, time, curve: Curves.easeInOutSine),
        sounds: const [Sounds.draw],
      );
    });

    yield* ref.stage("straight_line", (ref) sync* {
      ref.plan(const Duration(seconds: 6));
      ref.say(
        "And look at the very end. The delay goes up in a straight line, and suddenly nothing gets lost anymore.",
      );

      yield* ref.beat(
        "finish_trace",
        3.seconds,
        (time) => fullSpeedPlay(oneSecond, time, curve: Curves.easeOutSine),
        sounds: const [Sounds.draw],
      );
      yield* ref.beat(
        "mark_line",
        500.ms,
        (time) => fullSpeedMarks[2](1, time, curve: Curves.linear),
        marks: const {"lands": .35},
        sounds: [Sounds.pop.at("lands")],
      );
    });

    yield* ref.stage("three_strange_things", (ref) sync* {
      ref.plan(const Duration(seconds: 6));
      ref.say(
        "So that's three strange things. Let's go through them one by one, starting with that climb.",
      );

      // The labels go first; only then does the chart tuck into the corner,
      // making room for the next scene to open the card up.
      yield* ref.beat(
        "hide_labels",
        510.ms,
        (time) => fullSpeedLabels(0, time, curve: Curves.easeInOut),
      );
      yield* ref.beat(
        "dock_chart",
        1190.ms,
        (time) => fullSpeedChart.to(const Place.rect(cornerChartSlot), time),
        marks: const {"fastest": .35},
        sounds: [Sounds.swish.at("fastest")],
      );
    });
    ref.set(skyClock.speed, 0.0);
    // The second is over: its replay leaves the card to the queue itself,
    // and its chart to the thumbnail the next scenes tick off.
    yield* ref(
      [
        fullSpeedReplay.leave(duration: Duration.zero),
        fullSpeedChart.leave(duration: Duration.zero),
        cornerChart.fadeIn(duration: Duration.zero),
      ].all(),
    );
  }

  /// Scene 5's picture, until the stage has come in over it.
  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final arrive = ref.watch(fullSpeedArrive);
      if (arrive >= 1) return const SizedBox.shrink();
      return TimestampView(leave: (arrive / _boxLands).clamp(0.0, 1.0));
    },
  );
}

/// Where things stand, in sky canvas units.
abstract final class _At {
  static const card = SkyStage.smallCard;

  static const slots = 8;

  /// Where the full chart's plots stand before it shrinks into the corner:
  /// they fill the room below the card, since nothing else needs it until
  /// then (see [_chartBox]).
  static const chartPlots = Rect.fromLTRB(170, 420, 1830, 1020);
}

/// The full chart's box, which holds what it draws beyond its plots.
final _chartBox = _chartMargin.inflateRect(_At.chartPlots);
final _chartMargin = OneSecondChart.marginAround(_At.chartPlots);

/// The queue picture inside the card, laid out as the next scene's
/// [QueueView] in [SkyStage.smallQueue], so the rail does not move as the
/// stage opens; in sky canvas units.
@immutable
class _Track {
  const _Track();

  QueueLayout get layout => QueueLayout(
    _At.slots,
    SkyStage.smallQueue.width / const QueueLayout(_At.slots, 1).width,
  );
  double get pitch => layout.pitch;
  Offset get origin => SkyStage.smallQueue.topLeft;
  double get middle => origin.dy + layout.centerY;
  double get rail => origin.dx + layout.rail().left;
  double get intake => origin.dx + layout.headLeft;
  double slotX(double slot) => origin.dx + layout.x(slot);
}

const _track = _Track();

class _Chart extends ConsumerWidget {
  const _Chart();

  @override
  Widget build(BuildContext context, WidgetRef ref) => CustomPaint(
    painter: _ChartPainter(
      colors: OneSecondColors.of(context),
      labels: ref.watch(fullSpeedLabels),
      sent: ref.watch(fullSpeedSent),
      expected: ref.watch(fullSpeedExpected),
      play: ref.watch(fullSpeedPlay),
      spike: ref.watch(fullSpeedSpike),
      marks: [for (final mark in fullSpeedMarks) ref.watch(mark)],
      checks: [for (final check in cornerChartChecks) ref.watch(check)],
      normal: ref.watch(fullSpeedNormal),
      ghost: ref.watch(fullSpeedGhost),
    ),
  );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.colors,
    required this.labels,
    required this.sent,
    required this.expected,
    required this.play,
    required this.spike,
    required this.marks,
    required this.checks,
    required this.normal,
    required this.ghost,
  });

  final OneSecondColors colors;
  final double labels;
  final double sent;
  final double expected;
  final double play;
  final double spike;
  final List<double> marks;
  final List<double> checks;
  final double normal;
  final double ghost;

  @override
  void paint(Canvas canvas, Size size) {
    // The chart shows less detail the further it has shrunk from its full
    // width to the corner's.
    final shrunk =
        (_chartBox.width - size.width) /
        (_chartBox.width - cornerChartSlot.width);
    canvas.drawOneSecondChart(
      OneSecondChart(
        rect: Offset.zero & size,
        colors: colors,
        detail: 1 - shrunk.clamp(0.0, 1.0),
        labels: labels,
        sent: sent,
        expected: expected,
        played: play,
        spike: spike,
        marks: marks,
        checks: checks,
        normal: normal,
        ghost: ghost,
        margin: _chartMargin,
      ),
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}

class _Replay extends ConsumerWidget {
  const _Replay();

  @override
  Widget build(BuildContext context, WidgetRef ref) => CustomPaint(
    painter: _ReplayPainter(
      look: SkyLook.of(context),
      clock: ref.watch(skyClock),
      play: ref.watch(fullSpeedPlay),
      normal: ref.watch(fullSpeedNormal),
      wired: ref.watch(satellite.wired),
      railInk: Theme.of(context).colorScheme.onSurface,
    ),
  );
}

/// Paints the replay on the small card: it is drawn in sky canvas units,
/// from the card's own corner.
class _ReplayPainter extends CustomPainter {
  _ReplayPainter({
    required this.look,
    required this.clock,
    required this.play,
    required this.normal,
    required this.wired,
    required this.railInk,
  });

  final SkyLook look;
  final double clock;
  final double play;
  final double normal;

  /// See [SatelliteActor.wired].
  final double wired;

  /// The ink the rail is drawn in, as in [QueueView].
  final Color railInk;

  Color get _packet => look.shapes[0];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(-_At.card.left, -_At.card.top)
      ..save()
      ..translate(_track.origin.dx, _track.origin.dy)
      ..drawQueueRail(
        _track.layout,
        rail: railInk.withValues(alpha: 0.06),
        divider: railInk.withValues(alpha: 0.12),
      )
      ..restore()
      // Packets slide into the head as it takes them, and are gone.
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          _At.card.left,
          _At.card.top,
          _track.intake,
          _At.card.bottom,
        ),
      );
    _waiting(canvas);
    for (final (x, tile) in [..._tiles(), ..._wiredTiles()]) {
      canvas.drawTile(
        Offset(x, _track.middle),
        _track.layout.tile,
        _packet.withValues(alpha: tile),
        round: 0.26,
      );
    }
    canvas
      ..restore()
      ..drawTransmitterHead(
        Offset(_track.intake, _track.middle),
        _track.pitch,
        look.shapes[1],
      )
      ..restore();
  }

  /// Before the second starts, a few packets shimmer at the entrance; they
  /// go in as either link's stream starts, and come back as the wired
  /// queue leaves.
  void _waiting(Canvas canvas) {
    final fade =
        (1 - (play / 30).clamp(0.0, 1.0)) *
        (1 - wired * (_wiredTime / 30).clamp(0.0, 1.0));
    if (fade <= 0) return;
    for (var index = 0; index < 3; index++) {
      final glow = 0.5 + 0.5 * math.sin(clock * 2.6 + index * 2.1);
      canvas.drawTile(
        Offset(
          _track.rail - 18 - index * 22,
          _track.middle + 3 * math.sin(clock * 1.9 + index * 1.3),
        ),
        22,
        _packet.withValues(alpha: fade * (0.45 + 0.4 * glow)),
        round: 0.3,
      );
    }
  }

  /// The packets in the queue, as (x, alpha): a conveyor that moves with
  /// the received rate. Slot 0 is at the head; packets enter at the back,
  /// slide forward and into the head. Over the playback's last stretch no
  /// new packets enter and the rest drain out.
  List<(double, double)> _tiles() {
    final stop = conveyorAt(_drainFrom);
    // Offsets packet numbers so that the queue is whole slots when the
    // drain starts, and no packet is left half way in.
    final offset = stop - stop.floor();
    final drain = Curves.easeInOut.transform(
      ((play - _drainFrom) / (oneSecond - _drainFrom)).clamp(0.0, 1.0),
    );
    final moved = conveyorAt(play) + drain * (_At.slots + 1);
    if (play < _drainFrom) {
      return _ride(moved, offset, _At.slots * fillAt(play));
    }
    return _ride(
      moved,
      offset,
      0,
      entered: (k) => k + offset - stop <= _At.slots - 1 ? 1 : 0,
    );
  }

  /// The playback of a normal wired link, in milliseconds of send time,
  /// drawn along with its delay line.
  double get _wiredTime => oneSecond * normal;

  /// The packets of a normal wired link's queue, as (x, alpha), shown as
  /// far as the satellite has turned into the router: its conveyor moves
  /// at the link's full rate from the start, and the queue fills while
  /// the normal delay line draws, then holds full.
  List<(double, double)> _wiredTiles() {
    if (wired <= 0 || normal <= 0) return const [];
    final time = _wiredTime;
    // Past the climb, Starlink's conveyor runs at the plateau rate, which
    // the wired link has from the first moment.
    final pace =
        (conveyorAt(oneSecond) - conveyorAt(climbTime)) /
        (oneSecond - climbTime);
    // The delay line jumps up almost at once; the queue takes its time
    // filling, over the first stretch of the line, so the eye can follow.
    final fill = Curves.easeInOut.transform(
      (normal / _wiredFill).clamp(0.0, 1.0),
    );
    return [
      for (final (x, tile) in _ride(pace * time, 0, _At.slots * fill))
        (x, tile * wired),
    ];
  }

  /// The packets on a conveyor that has [moved] slots, packet numbers
  /// shifted by [offset], as (x, alpha). Each has [entered] the queue
  /// from 0 to 1, sliding in from the back; by default as far as the
  /// queue's [fill] in slots reaches its slot.
  List<(double, double)> _ride(
    double moved,
    double offset,
    double fill, {
    double Function(int k)? entered,
  }) {
    final slotX = _track.slotX;
    final entrance = slotX(_At.slots.toDouble());
    final tiles = <(double, double)>[];
    for (var k = moved.floor() - 2; k < moved.floor() + _At.slots + 2; k++) {
      final slot = k + offset - moved;
      // A packet already past the front slot only shows once the stream
      // runs; before it, nothing has entered.
      final into =
          entered?.call(k) ?? (fill - math.max(slot, 0)).clamp(0.0, 1.0);
      if (into <= 0) continue;
      final settled = slotX(slot);
      final x =
          entrance + (settled - entrance) * Curves.easeOut.transform(into);
      tiles.add((x, into));
    }
    return tiles;
  }

  @override
  bool shouldRepaint(_ReplayPainter old) => true;
}
