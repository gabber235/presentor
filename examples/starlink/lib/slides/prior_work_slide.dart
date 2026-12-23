import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/sky/dips_chart.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/slides/packet_path_slide.dart";
import "package:starlink/sounds.dart";

/// How far scene 3's world has sunk away, from 0 to 1.
final priorSink = Signal.constant(0.0, debugLabel: "prior_sink");

/// How much of the minute the throughput lines have drawn, from 0 to 1.
final priorDraw = Signal.constant(0.0, debugLabel: "prior_draw");

/// How far the chart's title has faded in.
final priorTitle = Signal.constant(0.0, debugLabel: "prior_title");

/// How far the box around one second has faded in, and its breath.
final priorBox = Signal.constant(0.0, debugLabel: "prior_box");
final priorBreath = Signal.constant(0.0, debugLabel: "prior_breath");

/// How far the view has zoomed into the boxed second, linear from 0 to 1;
/// the painter eases it.
final priorZoom = Signal.constant(0.0, debugLabel: "prior_zoom");

/// How far the minute's lines step back for the paper's own question, from
/// 0 to 1.
final priorAsk = Signal.constant(0.0, debugLabel: "prior_ask");

/// Where scene 4's chart lays its plot out, in sky canvas units: across
/// the whole slide, with its title above and its time axis below. The
/// questions that drop in at the top fit above it, so it keeps this room
/// throughout.
const priorPlot = Rect.fromLTRB(150, 210, 1730, 900);

/// Scene 4: what earlier studies measured, a sample a second, and the
/// single second this paper looks inside.
class PriorWorkSlide extends Slide {
  const PriorWorkSlide();

  @override
  String get id => "PriorWorkSlide";

  @override
  String get label => "Known, and not known";

  /// Its loops play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("earlier_studies", (ref) sync* {
      ref.plan(const Duration(seconds: 13));
      ref.say(
        "Now, people have measured Starlink before. They found that the speed dips every 15 seconds, and that BBR does better than Cubic.",
      );
      // Scene 3's world keeps moving while it sinks.

      yield* ref.beat(
        "show_studies",
        3900.ms,
        (time) => [
          priorSink(1, time * (14 / 39), curve: Curves.linear),
          [
            Choreographer.wait(time * (9 / 39)),
            priorDraw(1, time * (24 / 39), curve: Curves.easeInOut),
            priorTitle(1, time * (6 / 39), curve: Curves.easeOut),
          ].sequence(),
        ].all(),
        marks: {
          "fastest": .15,
          "draw": 11 / 39,
          "twelve": 1643 / 3900,
          "twenty_seven": 2030 / 3900,
          "forty_two": 2389 / 3900,
          "fifty_seven": 2922 / 3900,
          "title": 33 / 39,
        },
        sounds: [
          Sounds.whoosh.at("fastest"),
          Sounds.draw.at("draw"),
          for (final mark in [
            "twelve",
            "twenty_seven",
            "forty_two",
            "fifty_seven",
          ])
            Sounds.dip.at(mark),
        ],
      );
    });

    yield* ref.stage("whole_seconds", (ref) sync* {
      ref.plan(const Duration(seconds: 10));
      ref.say(
        "But they looked at whole seconds and minutes. Nobody looked at what happens within a single second.",
      );

      yield* ref.beat(
        "box",
        400.ms,
        (time) => priorBox(1, time, curve: Curves.easeOut),
        marks: const {"lit": .3},
        sounds: [Sounds.click.at("lit")],
      );
      yield ref.loopScript("breath", (ref) sync* {
        yield* ref(priorBreath(1, 1.seconds, curve: Curves.easeInOut));
        yield* ref(priorBreath(0, 1.seconds, curve: Curves.easeInOut));
      });
      // The zoom lands on "within a single second".
      yield* ref.waitFor(2200.ms);
      yield* ref.beat(
        "zoom",
        1700.ms,
        (time) => priorZoom(1, time, curve: Curves.linear),
        marks: const {"fastest": .33},
        sounds: [Sounds.whoosh.at("fastest")],
      );
    });

    yield* ref.stage("three_questions", (ref) sync* {
      ref.plan(const Duration(seconds: 17));
      ref.say(
        "And that's exactly what this paper does. It zooms in on one second, and asks three questions. What happens inside the queue? How do different flows share it? And what does that mean for TCP?",
      );

      // Each question drops in, in the middle, as it is asked, pushing the
      // ones before it to the left; once all three are asked they move up
      // into the question row.
      yield* ref.beat(
        "step_back",
        900.ms,
        (time) => priorAsk(1, time, curve: Curves.easeInOut),
      );
      for (final (index, (name, wait)) in [
        ("first", 3900.ms),
        ("second", 1400.ms),
        ("third", 1400.ms),
      ].indexed) {
        yield* ref.beat(
          name,
          700.ms,
          (time) => questionDrops[index](1, time, curve: Curves.linear),
          wait: wait,
          marks: const {"lands": .42},
          sounds: [Sounds.pop.at("lands")],
        );
      }
      yield* ref.beat(
        "settle",
        1100.ms,
        (time) => questionSettle(1, time, curve: Curves.linear),
        wait: 900.ms,
        marks: const {"fastest": .5},
        sounds: [Sounds.swish.at("fastest")],
      );
    });
    // Scene 3's world is gone after this scene, so its clocks stop.
    ref
      ..set(pathTime.speed, 0.0)
      ..set(pathFlow.speed, 0.0);
  }

  @override
  Widget build(BuildContext context) => const _PriorWork();
}

class _PriorWork extends ConsumerWidget {
  const _PriorWork();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PacketPathView(sink: ref.watch(priorSink)),
        const PriorWorkChart(),
        const QuestionChips(),
      ],
    );
  }
}

/// Scene 4's chart of earlier studies as it stands, at [shown]; scene 5
/// fades it out as it opens.
class PriorWorkChart extends ConsumerWidget {
  const PriorWorkChart({super.key, this.shown = 1});

  final double shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return Opacity(
      opacity: shown,
      child: CustomPaint(
        size: Size.infinite,
        painter: _ChartPainter(
          look: SkyLook.of(context),
          text: slide.caption.copyWith(fontWeight: FontWeight.w700),
          draw: ref.watch(priorDraw),
          title: ref.watch(priorTitle),
          box: ref.watch(priorBox),
          breath: ref.watch(priorBreath),
          zoom: ref.watch(priorZoom),
          asked: ref.watch(priorAsk),
        ),
      ),
    );
  }
}

/// Draws scene 4's minute chart on the sky canvas, scaled to the slide.
class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.look,
    required this.text,
    required this.draw,
    required this.title,
    required this.box,
    required this.breath,
    required this.zoom,
    required this.asked,
  });

  final SkyLook look;
  final TextStyle text;
  final double draw;
  final double title;
  final double box;
  final double breath;
  final double zoom;

  /// How far the paper's own question has come in; the lines step back.
  final double asked;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / skyCanvas.width)
      ..drawDipsChart(
        look: look,
        text: text,
        draw: draw,
        title: title,
        box: box,
        breath: breath,
        zoom: zoom,
        asked: asked,
        plot: priorPlot,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.draw != draw ||
      old.title != title ||
      old.box != box ||
      old.breath != breath ||
      old.zoom != zoom ||
      old.asked != asked ||
      old.look != look;
}
