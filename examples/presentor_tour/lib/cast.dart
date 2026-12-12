import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:presentor_tour/logos.dart";
import "package:presentor_tour/mini_slide.dart";
import "package:presentor_tour/world.dart";

// The recurring cast: the brand mark's four pieces (the back card, the
// window, the tile and the sun) and what joins them in later scenes.

/// The stars behind everything, twinkling on sky time for the whole deck
/// and stepping aside for the sun.
final stars = BoxActor(
  "stars",
  Place.rect(Offset.zero & canvas),
  (context) => const _Stars(),
  order: -10,
);

final _field = TileStars.scatter(
  center: stageCenter,
  area: Offset.zero & canvas,
  count: 54,
  seed: 23,
);

class _Stars extends ConsumerWidget {
  const _Stars();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time = ref.watch(skyTime);
    final at = ref.watch(sun.place);
    return CustomPaint(
      painter: _StarsPainter(
        time: time,
        look: SkyLook.of(context),
        passing: [if (at is RectPlace) at.rect.center],
      ),
    );
  }
}

/// Where the running heading's words stand; no star shines behind them.
const _heading = Rect.fromLTRB(80, 40, 1100, 200);

class _StarsPainter extends CustomPainter {
  _StarsPainter({
    required this.time,
    required this.look,
    required this.passing,
  });

  final double time;
  final SkyLook look;
  final List<Offset> passing;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.inspectAs("stars");
    // Stars fade where the heading and the content stand, so they never sit
    // behind a word.
    _field.draw(
      canvas,
      look,
      time: time,
      passing: passing,
      fade: (at) => _heading.contains(at)
          ? 0
          : room.deflate(120).contains(at)
          ? 0.35
          : 1,
    );
  }

  @override
  bool shouldRepaint(_StarsPainter old) =>
      old.time != time || old.look != look || old.passing != passing;
}

/// The mark's grape card behind the window. In scene 7 it becomes the
/// presenter window.
final backCard = BoxActor(
  "back card",
  Place.rect(mark.place(mark.back, markCenter, markScale)),
  (context) => const _BackCard(),
  order: 1,
);

class _BackCard extends ConsumerWidget {
  const _BackCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final face = ref.watch(presenterFace);
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide;
        final radius = Radius.circular(math.min(side * 0.2, 34));
        return Container(
          decoration: BoxDecoration(
            color: Color.lerp(slide.shape(3), slide.surface, face),
            borderRadius: BorderRadius.all(radius),
            border: face > 0
                ? Border.all(
                    color: slide.shape(3).withValues(alpha: face),
                    width: 6,
                  )
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: face <= 0
              ? null
              : Opacity(opacity: face, child: const _PresenterView()),
        );
      },
    );
  }
}

/// The presenter window: a title bar, the note being said, the next slide
/// and the clock.
class _PresenterView extends ConsumerWidget {
  const _PresenterView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final bar = ref.watch(appFrame);
    final seconds = 42 + ref.watch(skyTime).floor() % 60;
    final clock =
        "${(seconds ~/ 60).toString().padLeft(2, "0")}:"
        "${(seconds % 60).toString().padLeft(2, "0")}";
    return FittedBox(
      child: SizedBox(
        width: 660,
        height: 552,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: bar,
                child: Container(
                  height: 52,
                  color: slide.shape(3),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      for (final shade in [4, 1, 2]) ...[
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: slide.shape(shade),
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 18),
                        ),
                        const SizedBox(width: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(36),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        "So the sun goes down, and the city lights come on.",
                        style: slide.heading.copyWith(
                          fontSize: 50,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 28),
                    Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: const SizedBox(
                            width: 200,
                            height: 112.5,
                            child: FittedBox(
                              child: MiniSlide(
                                still: MiniMoment(time: 9, night: 1, lights: 1),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          clock,
                          style: slide.numbers.copyWith(
                            fontSize: 52,
                            color: slide.shape(3),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The mark's white card with the blue edge: the slide inside the slide.
/// It holds the prompt, then the small talk, as its faces say.
final window = BoxActor(
  "window",
  Place.rect(mark.place(mark.front, markCenter, markScale)),
  (context) => const _Window(),
  order: 2,
);

class _Window extends ConsumerWidget {
  const _Window();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final mark = ref.watch(markFace);
    final prompt = ref.watch(promptFace);
    final shown = ref.watch(slideFace);
    final browser = ref.watch(browserFrame);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final side = size.shortestSide;
        final radius = math.min(side * 0.19, 30.0);
        final edge = math.min(side * 0.112, 7.0);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: slide.surface,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: slide.shape(0), width: edge),
          ),
          // Its faces sit inside the edge, not under it.
          child: Padding(
            padding: EdgeInsets.all(edge),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(math.max(radius - edge, 0)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (mark > 0)
                    Opacity(
                      opacity: mark,
                      child: CustomPaint(painter: _MarkInside(slide)),
                    ),
                  if (shown > 0)
                    Opacity(
                      opacity: shown,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (browser > 0) _BrowserBar(browser),
                          const Expanded(
                            child: FittedBox(
                              fit: BoxFit.cover,
                              clipBehavior: Clip.hardEdge,
                              child: MiniSlide(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (prompt > 0)
                    Opacity(opacity: prompt, child: const _Prompt()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The faint shapes inside the mark's front card.
class _MarkInside extends CustomPainter {
  _MarkInside(this.slide);

  final SlideTheme slide;

  @override
  void paint(Canvas canvas, Size size) {
    // In the mark's units, from the front card's top left (14, 27).
    final unit = size.width / mark.front.width;
    Offset at(double x, double y) => Offset((x - 14) * unit, (y - 27) * unit);
    canvas
      ..drawCircle(
        at(59, 49),
        10 * unit,
        Paint()..color = slide.shape(1).withValues(alpha: 0.26),
      )
      ..drawCircle(
        at(69, 39),
        13 * unit,
        Paint()..color = slide.shape(1).withValues(alpha: 0.52),
      );
    canvas
      ..save()
      ..translate(at(27, 63).dx, at(27, 63).dy)
      ..rotate(-20 * math.pi / 180);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: 18 * unit,
          height: 18 * unit,
        ),
        Radius.circular(4.5 * unit),
      ),
      Paint()..color = slide.shape(2).withValues(alpha: 0.34),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkInside old) => old.slide != slide;
}

/// A browser's bar over the small talk: three dots and the address.
class _BrowserBar extends StatelessWidget {
  const _BrowserBar(this.shown);

  final double shown;

  @override
  Widget build(BuildContext context) {
    final slide = context.slide;
    return ClipRect(
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: shown,
        child: Container(
          height: 56,
          color: slide.surface,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              for (final shade in [4, 1, 2]) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: slide.shape(shade),
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 16),
                ),
                const SizedBox(width: 10),
              ],
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  height: 34,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: slide.tintOf(slide.shape(0)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    "day-and-night.web.app",
                    style: slide.small.copyWith(fontSize: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The prompt: the agents' logos over the text being typed, with the caret
/// after it.
class _Prompt extends ConsumerWidget {
  const _Prompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final text = ref.watch(promptText);
    final typed = ref.watch(promptTyped);
    final caret = ref.watch(caretShown);
    final blink = caret * (0.55 + 0.45 * math.cos(ref.watch(skyTime) * 5));
    final shown = text.substring(0, typed.floor().clamp(0, text.length));
    final design = promptDesign(text);
    return FittedBox(
      child: SizedBox.fromSize(
        size: design,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(56, 40, 56, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const AgentLogos(size: 60, gap: 26),
              const SizedBox(height: 30),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: shown),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Transform.rotate(
                          angle: mark.tileTurn,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: slide.shape(2).withValues(alpha: blink),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const SizedBox.square(dimension: 30),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                style: slide.subtitle.copyWith(
                  fontSize: text == setupLine ? 46 : 52,
                  color: slide.ink,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mark's mint tile; in scenes 2 and 6 it is the agent's caret.
final tile = BoxActor(
  "tile",
  Place.rect(mark.place(mark.tile, markCenter, markScale)),
  (context) => const _Tile(),
  order: 3,
);

/// How far the tile is turned, in radians.
final tileTurn = Signal.constant(mark.tileTurn, debugLabel: "tile turn");

class _Tile extends ConsumerWidget {
  const _Tile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final turn = ref.watch(tileTurn);
    return LayoutBuilder(
      builder: (context, constraints) => Transform.rotate(
        angle: turn,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.slide.shape(2),
            borderRadius: BorderRadius.circular(
              constraints.biggest.shortestSide * 0.25,
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark's sun; in scene 6 it is the light that looks along the strip.
final sun = BoxActor(
  "sun",
  Place.rect(mark.place(mark.sun, markCenter, markScale)),
  (context) => const _Sun(),
  order: 4,
);

class _Sun extends ConsumerWidget {
  const _Sun();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pulse = 0.5 + 0.5 * math.sin(ref.watch(skyTime) * 1.4);
    return CustomPaint(painter: _SunPainter(context.slide.shape(1), pulse));
  }
}

class _SunPainter extends CustomPainter {
  _SunPainter(this.color, this.pulse);

  final Color color;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // The glow reaches the edge of the box; the disc is smaller.
    final radius = size.shortestSide / 2 / sunGlow;
    canvas.inspectAs("sun");
    canvas
      ..drawCircle(
        center,
        radius * (sunGlow - 0.1 + 0.1 * pulse),
        Paint()..color = color.withValues(alpha: 0.16 + 0.1 * pulse),
      )
      ..drawCircle(center, radius, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SunPainter old) =>
      old.color != color || old.pulse != pulse;
}

/// The word beside the opening mark.
final wordmarkText = LetterTextProperties("", debugLabel: "wordmark");

final wordmark = BoxActor(
  "wordmark",
  Place.rect(Rect.fromLTWH(markCenter.dx + 230, 440, 820, 200)),
  (context) => Align(
    alignment: Alignment.centerLeft,
    child: LetterText(
      properties: wordmarkText,
      style: context.slide.display.copyWith(fontSize: 150, height: 1),
    ),
  ),
  order: 2,
);

/// The code the agent writes: the first page of the small talk.
const talkCode = """
class DaySlide extends Slide {
  @override
  String get heading => "Day";

  @override
  Iterable<Performer> animation(ref) sync* {
    ref.set(planet.spin, 1);
    yield* ref(planet.enter(Entrance.pop));
    yield* ref(sun.to(overPlanet, 900.ms));
    yield* ref.waitForInput();
  }
}""";

/// The line of [talkCode] that sets the planet's spin, counted from 1.
const spinLine = 7;

final code = CodeProperties("", debugLabel: "talk code");

/// The card with the code the agent writes.
final codeCard = BoxActor(
  "code card",
  Place.rect(codeCardDown),
  (context) => Container(
    decoration: context.slide.card,
    padding: const EdgeInsets.all(36),
    child: FittedBox(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 930,
        height: 620,
        child: SignaledCode(
          code,
          style: context.slide.code.copyWith(fontSize: 27, height: 1.5),
        ),
      ),
    ),
  ),
  order: 2,
);

/// The agents' logos on their own, over the film strip in scene 6.
final agentRow = BoxActor(
  "agent logos",
  Place.rect(logosOverStrip),
  (context) => const FittedBox(child: AgentLogos(size: 96, gap: 40)),
  order: 3,
);

/// The deck's credit at the bottom edge in scene 8.
final credit = BoxActor(
  "credit",
  Place.rect(
    Rect.fromCenter(center: const Offset(960, 1036), width: 600, height: 44),
  ),
  (context) => const Center(child: PresentorCredit()),
  order: 3,
);
