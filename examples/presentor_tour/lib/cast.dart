import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:presentor_tour/logos.dart";
import "package:presentor_tour/look.dart";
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
const _heading = Rect.fromLTRB(80, 30, 1840, 236);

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
    final face = ref.watch(presenterFace);
    // The card is grape in the deck's own look; the presenter window it
    // turns into shows the deck, so it wears the deck's look.
    final grape = context.slide.shape(3);
    return face > 0
        ? DeckLook(builder: (context, _) => _card(context, face, grape))
        : _card(context, face, grape);
  }

  Widget _card(BuildContext context, double face, Color grape) {
    final slide = context.slide;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide;
        final radius = Radius.circular(math.min(side * 0.2, 34));
        // As the presenter's face comes, the card stands on a laptop's base
        // and its screen draws in from the base's ends.
        final screen = Container(
          decoration: BoxDecoration(
            color: Color.lerp(grape, slide.surface, face),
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
        if (face <= 0) return screen;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: laptopInset * face),
                child: screen,
              ),
            ),
            Container(
              height: laptopBase * face,
              decoration: BoxDecoration(
                color: slide.shape(3).withValues(alpha: face),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(6),
                  bottom: Radius.circular(18),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What the presenter's notes say: the sun going down, then the lights.
final presenterNotes = LetterTextProperties(
  "The sun goes down.",
  typeIn: LetterEffect.rise(distance: 0.5),
  debugLabel: "presenter notes",
);

/// The presenter view on the laptop: a title bar, the slide the audience
/// sees, the next slide, the note being said and the clock.
class _PresenterView extends ConsumerWidget {
  const _PresenterView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final bar = ref.watch(appFrame);
    final lights = ref.watch(miniLights);
    final seconds = 42 + ref.watch(skyTime).floor() % 60;
    final clock =
        "${(seconds ~/ 60).toString().padLeft(2, "0")}:"
        "${(seconds % 60).toString().padLeft(2, "0")}";
    Widget screen(Widget child, {required double width}) => ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        height: width * 9 / 16,
        child: FittedBox(fit: BoxFit.cover, child: child),
      ),
    );
    return FittedBox(
      child: SizedBox(
        width: 620,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: bar,
                child: Container(
                  height: 40,
                  color: slide.shape(3),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final shade in [4, 1, 2]) ...[
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: slide.shape(shade),
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 14),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // The slide the audience sees, as it plays.
                        screen(const MiniSlide(), width: 336),
                        const SizedBox(width: 22),
                        Opacity(
                          opacity: 0.85,
                          child: screen(
                            MiniSlide(
                              still: lights < 0.5
                                  ? const MiniMoment(
                                      time: 9,
                                      night: 1,
                                      lights: 1,
                                    )
                                  : const MiniMoment(time: 2),
                            ),
                            width: 218,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: LetterText(
                            properties: presenterNotes,
                            style: slide.heading.copyWith(
                              fontSize: 36,
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          clock,
                          style: slide.numbers.copyWith(
                            fontSize: 44,
                            color: slide.accents[0],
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
  Widget build(BuildContext context, WidgetRef ref) =>
      DeckLook(builder: (context, look) => _face(context, ref, look));

  Widget _face(BuildContext context, WidgetRef ref, WindowLook look) {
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
            color: look.surface,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: look.edge, width: edge),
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
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.cover,
                              clipBehavior: Clip.hardEdge,
                              child: MiniSlide(look: look),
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

/// The prompt the window shows, [request] or [setupLine]. Each letter
/// rises into place out of a blur as it is typed, and the text is laid out
/// at its final two lines from the first letter, so nothing moves when the
/// typing wraps.
final prompt = LetterTextProperties(
  "",
  typeIn: LetterEffect.all([
    LetterEffect.rise(distance: 0.45),
    LetterEffect.focusIn(blur: 0.25),
  ]),
  debugLabel: "prompt",
);

/// How many letters' time each prompt letter takes to rise in.
const promptSpan = 4.0;

/// The size of the caret tile in a prompt's design units, and the gap
/// before it.
const caretSize = 36.0;
const caretGap = 10.0;

/// The prompt: the agents' logos over the text being typed, with the caret
/// after it.
class _Prompt extends ConsumerWidget {
  const _Prompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    final typing = ref.watch(prompt.typing);
    final text = typing.text;
    final caret = ref.watch(caretShown);
    final blink = caret * (0.55 + 0.45 * math.cos(ref.watch(skyTime) * 5));
    final design = promptDesign(text);
    final style = DefaultTextStyle.of(context).style.merge(
      slide.subtitle.copyWith(
        fontSize: design.fontSize,
        color: slide.ink,
        height: PromptDesign.lineHeight,
      ),
    );
    final width = design.width - 2 * PromptDesign.padding;
    final layout = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    // The caret stands after the front of the typing: every letter that has
    // started to rise.
    final steps = typing.progress >= 1
        ? text.length.toDouble()
        : typing.progress * (text.length + promptSpan - 1);
    final front = steps.clamp(0, text.length).ceil();
    final at = layout.getOffsetForCaret(TextPosition(offset: front), Rect.zero);
    final line = layout.preferredLineHeight;
    layout.dispose();
    return FittedBox(
      child: SizedBox.fromSize(
        size: design.size,
        child: Padding(
          padding: const EdgeInsets.all(PromptDesign.padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AgentLogos(size: PromptDesign.logos, gap: 32),
              const SizedBox(height: PromptDesign.logosGap),
              SizedBox(
                width: width,
                height: PromptDesign.lines * design.line,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: LetterText(properties: prompt, style: style),
                      ),
                    ),
                    if (blink > 0)
                      Positioned(
                        left: at.dx + caretGap,
                        top: at.dy + (line - caretSize) / 2,
                        child: Transform.rotate(
                          angle: mark.tileTurn,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: slide.shape(2).withValues(alpha: blink),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const SizedBox.square(dimension: caretSize),
                          ),
                        ),
                      ),
                  ],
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

/// A band of the accent that washes over the word once it stands.
final wordmarkShine = LetterRun(
  LetterEffect.shimmer(width: 3),
  debugLabel: "wordmark shine",
);

/// The word beside the opening mark: one after another, each letter comes
/// in condensed and light on the font's width and weight axes and
/// stretches out to its full width on a spring, and leaves the same way.
final wordmarkText = LetterTextProperties(
  "",
  typeIn: LetterEffect.stretch(weight: -550),
  tracks: [wordmarkShine],
  debugLabel: "wordmark",
);

final wordmark = BoxActor(
  "wordmark",
  Place.rect(Rect.fromLTWH(markCenter.dx + 300, 410, 1100, 260)),
  (context) => Align(
    alignment: Alignment.centerLeft,
    child: LetterText(
      properties: wordmarkText,
      style: context.slide.display.copyWith(fontSize: 200, height: 1),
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
    yield* ref.stage("day", (ref) sync* {
      ref.set(planet.spin, 1);
      yield* ref(planet.enter());
      yield* ref(sun.to(overhead, 900.ms));
    });
  }
}""";

/// The line of [talkCode] that sets the planet's spin, counted from 1.
const spinLine = 7;

final code = CodeProperties("", debugLabel: "talk code");

/// The card with the code the agent writes.
final codeCard = BoxActor(
  "code card",
  Place.rect(codeCardSide),
  (context) => const _CodeCard(),
  order: 2,
);

/// The spin's number in scene 3 rolls up from 1 to 4 as an odometer does.
final spinCount = LetterRun(
  LetterEffect.count(from: 1, curve: Curves.easeInOutCubic),
  on: LetterRange.digits,
  debugLabel: "spin count",
);

/// The number grows large while it rolls, and settles back.
final spinPulse = LetterRun(
  LetterEffect.pulse(scale: 3.6),
  on: LetterRange.digits,
  debugLabel: "spin pulse",
);

/// The number lights up, and stays lit.
final spinGlow = LetterRun(
  LetterEffect.glow(radius: 0.5),
  on: LetterRange.digits,
  debugLabel: "spin glow",
);

/// The number and the end of the line it stands in, drawn letter by letter
/// so it can roll, grow and glow; its growth pushes the end of the line
/// aside.
final spinNumber = LetterTextProperties(
  "4);",
  tracks: [
    LetterFollow(
      LetterEffect((letter, t) => LetterLook(tint: _numberColor(letter))),
      Signal.constant(1.0, debugLabel: "spin number tint"),
      time: (value) => value,
      on: LetterRange.digits,
    ),
    spinCount,
    spinPulse,
    spinGlow,
  ],
  debugLabel: "spin number",
);

/// The colour code gives a number ([CodeColors.number]).
Color _numberColor(Letter letter) {
  final accents = letter.tokens.accents;
  return accents[3 % accents.length];
}

/// How far the line that sets the spin is drawn over the code as its own
/// line, whose number can move, from 0 to 1.
final spinLineShown = Signal.constant(0.0, debugLabel: "spin line shown");

/// How tall a line of the code is, in [codeDesign] units.
const codeLine = 27 * 1.5;

/// The code on its card, seen through a view that closes in on
/// [spinLineView] as [codeFocus] goes to 1, like a camera on one line.
/// Once it is there, the line that sets the spin is drawn over its place,
/// unclipped, so its number can grow past the card.
class _CodeCard extends ConsumerWidget {
  const _CodeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focus = Curves.easeInOutCubic.transform(ref.watch(codeFocus));
    final view = Rect.lerp(Offset.zero & codeDesign, spinLineView, focus)!;
    final line = ref.watch(spinLineShown);
    final style = context.slide.code.copyWith(fontSize: 27, height: 1.5);
    Widget seen(Widget child, {required bool clip}) {
      final moved = OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: codeDesign.width,
        maxWidth: codeDesign.width,
        minHeight: codeDesign.height,
        maxHeight: codeDesign.height,
        child: Transform.translate(offset: -view.topLeft, child: child),
      );
      return FittedBox(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: view.size,
          child: clip ? ClipRect(child: moved) : moved,
        ),
      );
    }

    return Container(
      decoration: context.slide.card,
      padding: const EdgeInsets.all(codePadding),
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          // Once the line covers it, only the line shows through the view.
          if (line < 1) seen(SignaledCode(code, style: style), clip: true),
          if (line > 0)
            Opacity(
              opacity: line,
              child: seen(
                SizedBox.fromSize(
                  size: codeDesign,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        width: spinLineView.width,
                        top: (spinLine - 1) * codeLine,
                        child: _SpinLine(style),
                      ),
                    ],
                  ),
                ),
                clip: false,
              ),
            ),
        ],
      ),
    );
  }
}

/// The line that sets the spin as [SignaledCode] draws it in focus, with
/// its number and what follows in [spinNumber].
class _SpinLine extends StatelessWidget {
  const _SpinLine(this.style);

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = CodeColors.of(context);
    final fontSize = style.fontSize!;
    final tokens = const CodeText(
      talkCode,
    ).rows(CodeLanguage.dart)[spinLine - 1].tokens;
    final number = tokens.indexWhere(
      (token) => token.kind == CodeTokenKind.number,
    );
    return DecoratedBox(
      decoration: BoxDecoration(color: context.slide.card.color),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.highlight,
          border: Border(left: BorderSide(color: colors.focus, width: 3)),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: fontSize / 2),
          child: Row(
            children: [
              Text(
                "$spinLine".padLeft(2),
                style: style.copyWith(
                  color: colors.focus,
                  fontVariations: const [boldWeight],
                ),
              ),
              SizedBox(width: fontSize),
              Text.rich(
                TextSpan(
                  style: style,
                  children: [
                    for (final token in tokens.take(number))
                      TextSpan(
                        text: token.text,
                        style: colors.styleOf(token.kind, style),
                      ),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: LetterText(
                        properties: spinNumber,
                        style: colors.styleOf(CodeTokenKind.plain, style),
                      ),
                    ),
                  ],
                ),
                softWrap: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The agents' logos on their own, over the film strip in scene 6.
final agentRow = BoxActor(
  "agent logos",
  Place.rect(logosOverStrip),
  (context) => const FittedBox(
    child: AgentLogos(size: agentLogoSize, gap: agentLogoGap),
  ),
  order: 3,
);

/// The agent's magnifying glass in scene 6, that comes out of the agents'
/// logos and looks over every frame.
final lens = BoxActor(
  "lens",
  Place.rect(Rect.fromCircle(center: roomCenter, radius: lensRadius)),
  (context) => const _Lens(),
  order: 5,
);

/// How far the lens's box reaches from the middle of its glass.
const lensRadius = 150.0;

class _Lens extends StatelessWidget {
  const _Lens();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _LensPainter(context.slide));
}

class _LensPainter extends CustomPainter {
  _LensPainter(this.slide);

  final SlideTheme slide;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.inspectAs("lens");
    final unit = size.shortestSide / (2 * lensRadius);
    final middle = size.center(Offset.zero);
    final glass = 92 * unit;
    final ring = 16 * unit;
    final toHandle = const Offset(1, 1) / math.sqrt2;
    final handleStart = middle + toHandle * (glass + ring / 2);
    final handleEnd = middle + toHandle * (lensRadius - 6) * unit;
    canvas
      ..drawCircle(
        middle,
        glass,
        Paint()..color = slide.surface.withValues(alpha: 0.22),
      )
      ..drawLine(
        handleStart,
        handleEnd,
        Paint()
          ..color = slide.shape(3)
          ..strokeWidth = 30 * unit
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(
        middle,
        glass,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring
          ..color = slide.shape(3),
      )
      ..drawArc(
        Rect.fromCircle(center: middle, radius: glass * 0.72),
        math.pi * 1.1,
        math.pi * 0.35,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8 * unit
          ..strokeCap = StrokeCap.round
          ..color = slide.surface.withValues(alpha: 0.8),
      );
  }

  @override
  bool shouldRepaint(_LensPainter old) => old.slide != slide;
}

/// The audience in scene 7: a row of heads and shoulders in front of the
/// big screen.
final audience = BoxActor(
  "audience",
  Place.rect(audienceRow),
  (context) => const _Audience(),
  order: 3,
);

class _Audience extends StatelessWidget {
  const _Audience();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _AudiencePainter(context.slide.shape(3)));
}

/// Where each head stands along the row, from 0 to 1, how large it is,
/// and how far it sits back.
const _seats = [
  (0.1, 0.92, 0.30),
  (0.23, 1.0, 0.0),
  (0.36, 0.88, 0.36),
  (0.5, 1.04, 0.04),
  (0.64, 0.9, 0.32),
  (0.77, 1.0, 0.02),
  (0.9, 0.94, 0.28),
];

class _AudiencePainter extends CustomPainter {
  _AudiencePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.inspectAs("audience");
    // The row behind first, a shade lighter, so the front row stands out.
    final seats = [..._seats]..sort((a, b) => b.$3.compareTo(a.$3));
    for (final (along, scale, back) in seats) {
      final unit = size.height / 220 * scale * (1 - 0.18 * back);
      final x = size.width * along;
      final bottom = size.height;
      final paint = Paint()
        ..color = Color.lerp(color, const Color(0xFFFFFFFF), 0.25 * back)!;
      canvas
        ..drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(
              x - 78 * unit,
              bottom - 92 * unit,
              x + 78 * unit,
              bottom,
            ),
            topLeft: Radius.circular(60 * unit),
            topRight: Radius.circular(60 * unit),
          ),
          paint,
        )
        ..drawCircle(Offset(x, bottom - 140 * unit), 46 * unit, paint);
    }
  }

  @override
  bool shouldRepaint(_AudiencePainter old) => old.color != color;
}

/// The deck's credit at the bottom edge in scene 8.
final credit = BoxActor(
  "credit",
  Place.rect(
    Rect.fromCenter(center: const Offset(960, 1036), width: 600, height: 44),
  ),
  (context) => const Center(child: PresentorCredit()),
  order: 3,
);
