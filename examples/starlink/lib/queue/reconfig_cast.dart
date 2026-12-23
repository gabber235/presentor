/// Starlink's clock and what follows it, as actors on the stage: the dial
/// that keeps the clock, the download queue the reconfigurations are shown
/// on, and the received rate chart of its link through the
/// reconfigurations, which makes the queue's tap follow the clock too.
///
/// A scene says where the clock goes by naming its course; the dial plays
/// it, also while the scene waits and in the scenes after it:
///
/// ```dart
/// ref.set(reconfigCourse, Gliding(12, 2400.ms, curve: Curves.easeIn));
/// yield* ref.waitUntil(() => reconfigClockShows(ref, 12));
/// // or both in one line:
/// yield* reconfigClockTo(ref, Gliding(13, 2.seconds));
/// ```
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/burst/rail_zoom.dart";
import "package:starlink/queue/queue_actor.dart";
import "package:starlink/queue/queue_director.dart";
import "package:starlink/queue/rate_chart.dart";
import "package:starlink/queue/reconfiguration.dart";
import "package:starlink/queue/sky_cast.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/queue/tap.dart";
import "package:starlink/sky/flight_art.dart";
import "package:starlink/sky/packet_path.dart";
import "package:starlink/sky/starlink_clock.dart";

/// Where the clock's hand starts its first sweep: a minute before second
/// 8, so one turn passes every mark once and ends just before the tick.
const reconfigSweepFrom = -52.0;

/// Seconds on Starlink's clock, which the dial, the download tap and the
/// received rate chart all show. The dial is its one writer while it is on
/// stage ([reconfigClock]); a scene steers it through [reconfigCourse].
final reconfigTime = ClockSignal(
  start: reconfigSweepFrom,
  debugLabel: "rc_time",
);

/// Where Starlink's clock goes, as a value a scene names. The dial plays
/// it.
@immutable
sealed class ClockCourse {
  const ClockCourse();
}

/// The clock stands still.
class Halted extends ClockCourse {
  const Halted();
}

/// The clock glides to [second] in [duration] along [curve], from the
/// second it shows when the glide starts, and stands there. The slope of
/// [curve] at its ends is the pace the glide starts and ends at, so a run
/// of glides joins without a jolt. A glide arrives on [second] exactly, so
/// a scene can wait for it ([reconfigClockTo]).
class Gliding extends ClockCourse {
  const Gliding(this.second, this.duration, {this.curve = Curves.easeInOut});

  final double second;
  final Duration duration;
  final Curve curve;

  @override
  bool operator ==(Object other) =>
      other is Gliding &&
      other.second == second &&
      other.duration == duration &&
      other.curve == curve;

  @override
  int get hashCode => Object.hash(second, duration, curve);
}

/// The clock runs on at [pace] clock seconds a second, from the second it
/// shows, until the course changes. A run starts and stops at once, so a
/// scene that wants it to pick up or slow down glides into and out of it
/// with a [Gliding] whose curve starts or ends at that pace.
class Pacing extends ClockCourse {
  const Pacing(this.pace);

  final double pace;

  @override
  bool operator ==(Object other) => other is Pacing && other.pace == pace;

  @override
  int get hashCode => pace.hashCode;
}

/// The clock runs on by itself so that every reconfiguration can be
/// watched: [fast] clock seconds a second between reconfigurations,
/// braking smoothly over [brake] clock seconds to [slow] from just before
/// each tick until the tap has earned its bandwidth back, and [crawl]
/// through the break itself, so the stall lasts well over a second of the
/// talk and a drop out on screen stays up long enough to read. Like
/// [Pacing] it starts and stops at once.
class Lingering extends ClockCourse {
  const Lingering({
    this.fast = 4,
    this.slow = 0.12,
    this.crawl = 0.03,
    this.brake = 1.2,
  });

  final double fast;
  final double slow;
  final double crawl;
  final double brake;

  /// The pace at clock second [at], in clock seconds a second.
  double paceAt(double at) {
    if (reconfiguredLink.isBroken(at)) return crawl;
    final interval = ReconfiguredLink.intervalAt(at);
    final since =
        at - ReconfiguredLink.tickOf(interval) - reconfigurationRecovery;
    final until =
        ReconfiguredLink.tickOf(interval + 1) - reconfigurationLead - at;
    final clear = (math.min(since, until) / brake).clamp(0.0, 1.0);
    return slow + (fast - slow) * clear * clear * (3 - 2 * clear);
  }

  @override
  bool operator ==(Object other) =>
      other is Lingering &&
      other.fast == fast &&
      other.slow == slow &&
      other.crawl == crawl &&
      other.brake == brake;

  @override
  int get hashCode => Object.hash(fast, slow, crawl, brake);
}

/// The course of Starlink's clock. A scene sets it; the dial follows.
final reconfigCourse = Signal<ClockCourse>.constant(
  const Halted(),
  debugLabel: "rc_course",
);

/// Whether Starlink's clock shows [second]: the moment a [Gliding] to it
/// has arrived.
bool reconfigClockShows(AnimationRef ref, double second) =>
    ref.read(reconfigTime) == second;

/// Sets Starlink's clock on [course] and waits until it has arrived. The
/// wait ends at the exact moment the glide ends.
Iterable<Performer> reconfigClockTo(AnimationRef ref, Gliding course) sync* {
  ref.set(reconfigCourse, course);
  yield* ref.waitUntil(() => reconfigClockShows(ref, course.second));
}

/// Sets Starlink's clock on [course], as the movement of a beat as long as
/// the glide.
Choreographer reconfigClockGlide(AnimationRef ref, Gliding course) {
  ref.set(reconfigCourse, course);
  return Choreographer.wait(course.duration);
}

/// Cues the next [times] reconfigurations Starlink's clock passes, for their
/// sounds: each a beat `reconfigurations/pass` in the scope of [ref] that
/// hits [sound]. Yield it next to the scene; it moves nothing.
LoopPerformerFactory cueReconfigurations(
  AnimationRef ref, {
  required int times,
  required SoundKind sound,
}) => ref.loopScript("reconfigurations", (ref) sync* {
  final next = ReconfiguredLink.tickOf(
    ReconfiguredLink.intervalAt(ref.read(reconfigTime)) + 1,
  );
  yield* ref.waitUntil(() => ref.read(reconfigTime) >= next);
  yield* ref.beat("pass", 250.ms, Choreographer.wait, sounds: [sound]);
}, times: times);

/// Clock seconds the latest reconfiguration's mark on the dial stays
/// swollen: longer the faster the clock runs.
final reconfigFlashSpan = Signal.constant(0.25, debugLabel: "rc_flash");

/// How far the length of the break is marked on the received rate chart.
final reconfigBreakNote = Signal.constant(0.0, debugLabel: "rc_break_note");

/// How far the bracket between the old and the new level has drawn in.
final reconfigBracket = Signal.constant(0.0, debugLabel: "rc_bracket");

/// How far the main line is named after its new satellite instead of
/// the downlink, how far the dashed same satellite line has drawn across
/// the chart, and how far it has gone again.
final reconfigRelabel = Signal.constant(0.0, debugLabel: "rc_relabel");
final reconfigSame = Signal.constant(0.0, debugLabel: "rc_same");
final reconfigSameGone = Signal.constant(0.0, debugLabel: "rc_same_gone");

/// How far the chart has zoomed out from two seconds to a minute.
final reconfigZoom = Signal.constant(0.0, debugLabel: "rc_zoom");

/// The reconfiguration the chart's marks are about.
const _tick = 12.0;

/// The chart's window before it zooms out, and after, in clock seconds.
const _close = 2.0;
const _wide = 60.0;

/// Where the clock and the chart stand, in sky canvas units.
abstract final class ReconfigAt {
  /// Where the rates of the received rate chart span, below the card and
  /// in line with its queue (see [reconfigChartBox]).
  static const chartPlot = Rect.fromLTRB(470, 705, 1570, 978);

  /// The room right of the chart's line for its names.
  static const chartLabelRoom = 250.0;

  /// The room under the chart's axis: a reconfiguration's second, its line
  /// centred [tickLabelDrop] under it, in the slide's code style at
  /// [markSize], whose lines are 1.45 times as high.
  static const chartBelow = tickLabelDrop + markSize * 1.45 / 2;
  static const tickLabelDrop = 40.0;
  static const markSize = 24.0;

  /// The room left of the chart's rates: half the cased dashes of the
  /// same satellite line, 12 wide.
  static const chartReach = 6.0;

  /// The clock beside the chart, below the satellite: a dial of radius 80
  /// around (250, 850). A dial's box keeps [dialMargin] around its circle.
  static const clock = Rect.fromLTRB(90, 690, 410, 1010);

  /// The clock where it first comes in, over the sky right of the chart of
  /// the earlier studies: a dial of radius 160 around (1560, 620). And the
  /// box it grows out of, a dial of radius 96.
  static const clockIn = Rect.fromLTRB(1320, 380, 1800, 860);
  static const clockSeed = Rect.fromLTRB(1384, 444, 1736, 796);
}

/// The room a dial keeps around its circle, on every side of its box, for
/// the seconds of its marks.
const dialMargin = 80.0;

/// Starlink's clock. While it is on stage it keeps [reconfigTime] on the
/// course [reconfigCourse] names.
///
/// Guarantees:
///
/// * It is the one writer of the clock: a [Gliding] glides it exactly to
///   its second, a [Pacing] runs it at its pace, a [Lingering] at the pace
///   of the second it shows, read every 50 ms, a [Halted] holds it.
/// * A change of course never cuts a glide: the glide in flight ends on
///   its second, and the course after it starts there. After a jump or a
///   step back that cut a glide, the clock glides on to its second from
///   where it stands.
/// * It plays from [reconfigCourse] and the clock alone, so the course
///   carries from one slide into the next, and a jump or a step back plays
///   on the same way. The clock stands still once the dial has left.
final reconfigClock = BoxActor(
  "starlink clock",
  const Place.rect(ReconfigAt.clockIn),
  (context) => const StarlinkDial(),
  clocks: [reconfigTime],
  behaviour: (ref) sync* {
    while (true) {
      final course = ref.read(reconfigCourse);
      bool changed() => ref.read(reconfigCourse) != course;
      final pace = switch (course) {
        Pacing(:final pace) => pace,
        Lingering() => course.paceAt(ref.read(reconfigTime)),
        _ => 0.0,
      };
      if (ref.read(reconfigTime.speed) != pace) {
        ref.set(reconfigTime.speed, pace);
      }
      switch (course) {
        case Halted() || Pacing():
          break;
        case Gliding(:final second, :final duration, :final curve):
          if (!reconfigClockShows(ref, second)) {
            yield* ref(reconfigTime(second, duration, curve: curve));
          }
        case Lingering():
          while (true) {
            yield* ref.waitFor(_lingerStep, unless: changed);
            if (changed()) break;
            ref.set(reconfigTime.speed, course.paceAt(ref.read(reconfigTime)));
          }
      }
      yield* ref.waitUntil(changed);
    }
  },
);

/// How often a [Lingering] clock reads its pace again.
const _lingerStep = Duration(milliseconds: 50);

/// The download queue the reconfigurations are shown on, eight numbered
/// slots a packet each in the download colour, and its tap. The scenes
/// after the reconfiguration carry on with it.
final reconfigDownlink = QueueStage("rc_dl", arrivalGap: 0.9);
final reconfigTap = Tap("rc_dl");

/// Who sets the width of [reconfigTap], as a value a scene names.
/// [reconfigQueue] plays it.
@immutable
sealed class Allotment {
  const Allotment();
}

/// The scene sets the tap's rate itself, or an actor that shows the
/// allocation does ([reconfigChart]).
class Granted extends Allotment {
  const Granted();
}

/// Starlink allots the tap by what the queue earns (§4.2, §4.4): the tap
/// opens at [opening] Mbps a second up to [wide] while the queue stays
/// full, closes at [closing] Mbps a second down to [narrow] once it is
/// empty, and snaps back to [narrow] whenever Starlink's clock passes a
/// reconfiguration.
class Earned extends Allotment {
  const Earned({
    required this.opening,
    required this.closing,
    this.narrow = 100,
    this.wide = 340,
  });

  final double narrow;
  final double wide;
  final double opening;
  final double closing;

  @override
  bool operator ==(Object other) =>
      other is Earned &&
      other.narrow == narrow &&
      other.wide == wide &&
      other.opening == opening &&
      other.closing == closing;

  @override
  int get hashCode => Object.hash(narrow, wide, opening, closing);
}

/// Starlink allots the tap what the link is allocated at the second
/// Starlink's clock shows ([ReconfiguredLink.allocation]): every 50 ms the
/// tap closes [follow] of the gap to it, so it follows the clock without a
/// jolt where it starts, and its connection is down through every break
/// ([ReconfiguredLink.downAt]).
class Allocated extends Allotment {
  const Allocated({this.follow = 0.35})
    : assert(follow > 0 && follow <= 1, "the tap closes part of the gap");

  final double follow;

  @override
  bool operator ==(Object other) =>
      other is Allocated && other.follow == follow;

  @override
  int get hashCode => follow.hashCode;
}

/// Who sets the width of the download tap. A scene sets it; the queue
/// follows.
final reconfigAllotment = Signal<Allotment>.constant(
  const Granted(),
  debugLabel: "rc_allotment",
);

/// That queue in the main place of the stage's card.
final reconfigQueue = _AllottedQueue(
  "reconfigured download queue",
  reconfigDownlink,
  RailPlace.ofBox(SkyStage.queue, 8).on(SkyStage.card),
  tap: reconfigTap,
  colours: const PacketColours.all(PacketTint(0)),
  parent: skyCard,
);

/// A queue whose tap Starlink allots as [reconfigAllotment] says, next to
/// the traffic it plays.
///
/// Guarantees:
///
/// * Under [Earned] it is the one writer of the tap's rate, under
///   [Allocated] of its rate and its connection, in steps of 50 ms that
///   read the queue and the clock as they find them; under [Granted] it
///   leaves the tap alone.
/// * It plays from the allotment, the queue, the clock and the rate alone,
///   so the allotment carries into the next slide like the traffic does.
class _AllottedQueue extends QueueActor {
  _AllottedQueue(
    super.name,
    super.stage,
    super.place, {
    required Tap super.tap,
    super.colours,
    super.parent,
  });

  static const _step = Duration(milliseconds: 50);

  @override
  Iterable<Performer> behaviour(AnimationRef ref) sync* {
    yield ref.loopScript("allot", _allot);
    yield* super.behaviour(ref);
  }

  Iterable<Performer> _allot(AnimationRef ref) sync* {
    final allotment = ref.read(reconfigAllotment);
    switch (allotment) {
      case Granted():
        yield* ref.waitUntil(() => ref.read(reconfigAllotment) != allotment);
      case Earned(:final narrow, :final wide, :final opening, :final closing):
        var seen = ref.read(reconfigTime);
        while (ref.read(reconfigAllotment) == allotment) {
          final clock = ref.read(reconfigTime);
          final reset =
              ReconfiguredLink.intervalAt(clock) >
              ReconfiguredLink.intervalAt(seen);
          seen = clock;
          final rate = ref.read(tap!.rate);
          final queue = ref.read(stage.queue);
          final seconds = _step.inMicroseconds / 1e6;
          final next = reset
              ? narrow
              : queue.isFull
              ? math.min(wide, rate + opening * seconds)
              : queue.packets.isEmpty
              ? math.max(narrow, rate - closing * seconds)
              : rate;
          yield* ref(tap!.rate(next, _step, curve: Curves.linear));
        }
      case Allocated(:final follow):
        while (ref.read(reconfigAllotment) == allotment) {
          final clock = ref.read(reconfigTime);
          final rate = ref.read(tap!.rate);
          final allocated = reconfiguredLink
              .allocation(clock - 1, clock)
              .valueAt(clock);
          ref.set(tap!.down, ReconfiguredLink.downAt(clock));
          yield* ref(
            tap!.rate(
              rate + (allocated - rate) * follow,
              _step,
              curve: Curves.linear,
            ),
          );
        }
    }
  }
}

/// The box of [reconfigChart]: its rates span [ReconfigAt.chartPlot], with
/// the reconfigurations' seconds under the axis.
final reconfigChartBox = Plot.around(ReconfigAt.chartPlot, _chartMargin).box;

/// The room [reconfigChart] keeps round its rates.
final _chartMargin = RateChart.room(
  labelRoom: ReconfigAt.chartLabelRoom,
  below: ReconfigAt.chartBelow,
  reach: ReconfigAt.chartReach,
);

/// The received rate of the download link over Starlink's clock, below the
/// stage's card, with the scene's marks on it. While it is fully up, the
/// tap of [reconfigQueue] is as wide as the link's allocation says at that
/// second, and its connection is down through every break. While it comes
/// in or leaves, the tap is the scene's to set.
final BoxActor reconfigChart = BoxActor(
  "received rate chart",
  Place.rect(reconfigChartBox),
  (context) => const ReconfigChart(),
  behaviour: (ref) sync* {
    while (true) {
      yield* ref.waitUntil(() => ref.read(reconfigChart.presence) >= 1);
      // Once a frame while fully up. A step that ends a wait takes no
      // time, so the wait is only asked again once the chart is no longer
      // fully up; otherwise the thread would play this step a thousand
      // times in every frame.
      while (ref.read(reconfigChart.presence) >= 1) {
        final at = ref.read(reconfigTime);
        ref
          ..set(
            reconfigTap.rate,
            reconfiguredLink.allocation(at - 1, at).valueAt(at),
          )
          ..set(reconfigTap.down, ReconfiguredLink.downAt(at));
        yield const EmptyPerformer();
      }
    }
  },
);

/// The picture of [reconfigChart].
class ReconfigChart extends ConsumerWidget {
  const ReconfigChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final look = SkyLook.of(context);
    final now = ref.watch(reconfigTime);
    final zoom = ref.watch(reconfigZoom);
    // The zoom grows the window by the same factor every moment.
    final window = _close * math.pow(_wide / _close, zoom).toDouble();
    final marks = _Marks(
      link: reconfiguredLink,
      same: sameSatelliteLink,
      download: slide.shape(0),
      tick: slide.shape(3),
      ink: slide.ink,
      muted: slide.muted,
      // The sky behind the chart, which cases the dashes.
      paper: Color.lerp(look.skyTop, look.skyBottom, 0.8)!,
      code: slide.code.copyWith(
        fontSize: ReconfigAt.markSize,
        fontWeight: FontWeight.w700,
      ),
      relabel: ref.watch(reconfigRelabel),
      sameDrawn: ref.watch(reconfigSame),
      sameShown: 1 - ref.watch(reconfigSameGone),
      bracket: ref.watch(reconfigBracket),
      breakNote: ref.watch(reconfigBreakNote),
    );
    return RateChart(
      now: now,
      window: window,
      margin: _chartMargin,
      resolution: 0.005,
      lines: [
        RateLine(
          reconfiguredLink.received(now - window, now),
          slide.shape(0),
          "",
        ),
      ],
      foreground: marks.paint,
    );
  }
}

/// What is marked on the received rate chart: the reconfigurations on the
/// time axis, the line's name, the length of the break, the bracket
/// between two levels, the dashed same satellite line and the chart's
/// time span.
class _Marks {
  _Marks({
    required this.link,
    required this.same,
    required this.download,
    required this.tick,
    required this.ink,
    required this.muted,
    required this.paper,
    required this.code,
    required this.relabel,
    required this.sameDrawn,
    required this.sameShown,
    required this.bracket,
    required this.breakNote,
  });

  final ReconfiguredLink link;
  final ReconfiguredLink same;
  final Color download;
  final Color tick;
  final Color ink;
  final Color muted;

  /// The background behind the chart, which cases the dashes.
  final Color paper;
  final TextStyle code;
  final double relabel;
  final double sameDrawn;
  final double sameShown;
  final double bracket;
  final double breakNote;

  void paint(Canvas canvas, RateChartFrame frame) {
    // The ticks go over the dashes, whose casing would cut into them.
    _same(canvas, frame);
    _ticks(canvas, frame);
    _break(canvas, frame);
    _bracket(canvas, frame);
    _names(canvas, frame);
    canvas.drawText(
      "${frame.window.round()} s",
      code.copyWith(color: muted),
      Offset(frame.plot.area.right + 16, frame.plot.area.bottom),
    );
  }

  /// A grape dot on the axis at every reconfiguration that has happened,
  /// with its second of the minute under it, as on the chart of the
  /// earlier studies.
  void _ticks(Canvas canvas, RateChartFrame frame) {
    final now = frame.now;
    for (
      var interval = ReconfiguredLink.intervalAt(frame.start);
      ReconfiguredLink.tickOf(interval) <= now;
      interval++
    ) {
      final at = ReconfiguredLink.tickOf(interval);
      if (at < frame.start) continue;
      // Each one swells in as the line reaches it and fades at the left
      // edge as it leaves.
      final grow = ((now - at) / (frame.window * 0.02)).clamp(0.0, 1.0);
      final leave = ((at - frame.start) / (frame.window * 0.04)).clamp(
        0.0,
        1.0,
      );
      final swell = Curves.easeOut.transform(grow);
      final centre = Offset(frame.x(at), frame.plot.area.bottom);
      canvas.drawCircle(
        centre,
        10 * swell * leave,
        Paint()..color = tick.withValues(alpha: leave),
      );
      // The second under it is wider than the dot, so it fades out by the
      // time its own left end reaches the left edge.
      final second = ":${(at % 60).round()}";
      final area = frame.plot.area;
      final reach = code.measure(second).width / 2;
      final gone = ((centre.dx - reach - area.left) / (area.width * 0.04))
          .clamp(0.0, 1.0);
      if (gone <= 0) continue;
      canvas.drawText(
        second,
        code.copyWith(color: ink.withValues(alpha: swell * gone)),
        centre + const Offset(0, ReconfigAt.tickLabelDrop),
        anchor: Alignment.center,
      );
    }
  }

  /// The length of the break, named over the gap in the line.
  void _break(Canvas canvas, RateChartFrame frame) {
    if (breakNote <= 0) return;
    final from = frame.x(_tick);
    final to = frame.x(math.min(frame.now, _tick + reconfigurationBreak));
    final y = frame.plot.area.bottom - 70;
    final line = Paint()
      ..color = ink.withValues(alpha: 0.7 * breakNote)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(from, y - 10), Offset(from, y + 10), line)
      ..drawLine(Offset(to, y - 10), Offset(to, y + 10), line)
      ..drawLine(Offset(from, y), Offset(to, y), line);
    canvas.drawText(
      "50 ms",
      code.copyWith(color: ink.withValues(alpha: breakNote)),
      Offset(from - 18, y),
      anchor: Alignment.centerRight,
    );
  }

  /// The dashed line of a reconfiguration that kept its satellite, drawn
  /// in from the left over the solid one.
  void _same(Canvas canvas, RateChartFrame frame) {
    if (sameDrawn <= 0 || sameShown <= 0) return;
    final track = same.received(frame.start, frame.now);
    final until = frame.start + frame.window * sameDrawn;
    final path = frame.trace(track, 0.005, until: until);
    // Each dash is cased in the background, so the dashes cut through the
    // solid line wherever the two lie on top of each other.
    final casing = Paint()
      ..color = paper.withValues(alpha: sameShown)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      for (var from = 0.0; from < metric.length; from += 30) {
        canvas.drawPath(
          metric.extractPath(from, math.min(from + 14, metric.length)),
          casing,
        );
      }
    }
    frame.plot.drawSeries(
      canvas,
      path,
      download.withValues(alpha: sameShown),
      name: "satellite kept",
      dashed: (dash: 14, gap: 16),
    );
  }

  /// The line's name at its end: the downlink, or the satellite it moved
  /// to once the dashed line joins it, named just above it.
  void _names(Canvas canvas, RateChartFrame frame) {
    final now = frame.now;
    final solid = frame.y(link.settledAt(now));
    final at = Offset(frame.x(now) + 16, solid);
    frame
      ..label(canvas, "download", download.withValues(alpha: 1 - relabel), at)
      ..label(
        canvas,
        "satellite changed",
        download.withValues(alpha: relabel),
        at,
      );
    final named = ((sameDrawn - 0.85) / 0.15).clamp(0.0, 1.0) * sameShown;
    if (named > 0) {
      frame.label(
        canvas,
        "satellite kept",
        download.withValues(alpha: named),
        at - const Offset(0, 60),
      );
    }
  }

  /// A dotted guide at the level before the tick and a bracket from it
  /// down to the level after, with the size of the shift.
  void _bracket(Canvas canvas, RateChartFrame frame) {
    if (bracket <= 0) return;
    final now = frame.now;
    final before = frame.y(link.levelOf(ReconfiguredLink.intervalAt(now) - 1));
    final after = frame.y(link.received(now - 1, now).valueAt(now));
    // Well before the line's end, so the shift has room beside it.
    final x = frame.x(now) - 120;
    final drawn = Curves.easeInOut.transform(bracket);
    final color = ink.withValues(alpha: 0.7 * drawn);
    final guide = Paint()
      ..color = ink.withValues(alpha: 0.35 * drawn)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var dot = frame.x(_tick); dot < x; dot += 16) {
      canvas.drawCircle(Offset(dot, before), 2.5, guide);
    }
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // The lower foot stops just above the line instead of on it.
    final low = before + (after - 10 - before) * drawn;
    canvas.drawPath(
      Path()
        ..moveTo(x - 12, before)
        ..lineTo(x, before)
        ..lineTo(x, low)
        ..lineTo(x - 12, low),
      line,
    );
    final shift =
        1 -
        link.levelOf(ReconfiguredLink.intervalAt(now)) /
            link.levelOf(ReconfiguredLink.intervalAt(now) - 1);
    canvas.drawText(
      "≈ ${(shift * 100).round()}%",
      code.copyWith(color: ink.withValues(alpha: drawn)),
      Offset(x - 26, (before + after) / 2),
      anchor: Alignment.centerRight,
    );
  }
}

/// The picture of [reconfigClock]: the dial in the middle of its box (see
/// [dialMargin]), its hand at [reconfigTime].
class StarlinkDial extends ConsumerWidget {
  const StarlinkDial({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => CustomPaint(
    size: Size.infinite,
    painter: _DialPainter(
      look: SkyLook.of(context),
      label: context.slide.label.copyWith(
        letterSpacing: 1.6,
        fontWeight: FontWeight.w700,
      ),
      seconds: ref.watch(reconfigTime),
      flashSpan: ref.watch(reconfigFlashSpan),
    ),
  );
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.look,
    required this.label,
    required this.seconds,
    required this.flashSpan,
  });

  final SkyLook look;
  final TextStyle label;
  final double seconds;
  final double flashSpan;

  @override
  void paint(Canvas canvas, Size size) {
    final interval = ReconfiguredLink.intervalAt(seconds);
    final since = seconds - ReconfiguredLink.tickOf(interval);
    canvas.drawStarlinkDial(
      FlightArt(look, time: 0, screen: 1),
      centre: size.center(Offset.zero),
      radius: size.shortestSide / 2 - dialMargin,
      seconds: seconds,
      label: label,
      alpha: 1,
      // Each mark's second shows once the hand's first sweep from
      // [reconfigSweepFrom] has passed it.
      labelOf: (index) => (seconds - (reconfigurations[index] - 60)) / 0.6,
      latest: interval % 4,
      flash: 1 - (since / flashSpan).clamp(0.0, 1.0),
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.seconds != seconds ||
      old.flashSpan != flashSpan ||
      old.look != look ||
      old.label != label;
}
