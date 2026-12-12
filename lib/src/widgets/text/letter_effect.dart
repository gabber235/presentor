import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// What an effect does to a letter: its look at time [t].
///
/// For an effect that runs once, [t] goes from 0 (the letter's turn has not
/// come) to 1 (it is over), and it stays there before and after. For an
/// effect that loops, [t] counts cycles and keeps growing.
typedef LookAt = LetterLook Function(Letter letter, double t);

/// What an effect does to a letter with the part of its run from [tail] to
/// [head] shown, each from 0 to 1 in the letter's own time (counting
/// cycles for an effect that loops). Playing moves the head from 0 and
/// keeps the tail at 0.
typedef LookBetween =
    LetterLook Function(Letter letter, double tail, double head);

/// How a run takes an effect away ([LetterRun.rewind]).
enum LetterLeave {
  /// It plays backwards from wherever it got, as far as the head is ahead
  /// of the tail.
  backwards,

  /// It goes out the way it came in: its tail follows its head, so a mark
  /// drawn in from left to right also goes out from left to right.
  drawnOff,
}

/// An effect on the letters of a text: a value that gives every letter a
/// [LetterLook] for every moment of its run, and the [timing] it runs best
/// with.
///
/// Effects are values, so they combine into new effects:
///
/// ```dart
/// final arrive = LetterEffect.rise() & LetterEffect.recolor(); // at once
/// final popShake = LetterEffect.pop().then(LetterEffect.shake()); // in turn
/// final overlap = a.during(0, 0.6) & b.during(0.4, 1);        // overlapping
/// final leave = LetterEffect.rise().reversed;                 // backwards
/// ```
///
/// Writing a new one is writing its look at a time:
///
/// ```dart
/// final sink = LetterEffect((letter, t) => LetterLook(
///   offset: Offset(0, 0.5 * t),
///   opacity: 1 - t,
/// ));
/// ```
///
/// The named constructors are the effects that come with it. Entrances
/// (such as [LetterEffect.pop]) hide the letter at 0 and rest at 1;
/// emphasis (such as [LetterEffect.bounce]) rests at both ends; changes
/// (such as [LetterEffect.recolor]) rest at 0 and keep their look from 1 on;
/// loops (such as [LetterEffect.wave]) repeat once per cycle.
///
/// Every named effect eases: entrances and emphasis keep the curve their
/// motion is drawn with, and changes of colour, weight, size and opacity
/// follow [calm] unless given another `curve`. Marks are drawn as far as a
/// letter's time says and run as a [Sweep], whose front eases.
///
/// How a run takes an effect away ([LetterRun.rewind]) is its [leaves]:
/// it plays backwards, but an effect drawn between a tail and a head
/// ([LetterEffect.drawn]), such as a mark, goes out the way it came in,
/// its tail following its head, so a highlight drawn in from left to right
/// also goes out from left to right.
class LetterEffect {
  /// An effect with [lookAt] its look at a time: as far as the head is
  /// ahead of the tail. A run takes it away by playing it backwards.
  LetterEffect(LookAt lookAt, {LetterTiming timing = const Stagger()})
    : this._(
        (letter, tail, head) => lookAt(letter, head - tail),
        timing: timing,
        leaves: LetterLeave.backwards,
      );

  const LetterEffect._(this.look, {required this.timing, required this.leaves});

  /// An effect drawn between a tail and a head, as a mark is: playing it
  /// draws from 0 to its head, and taking it away ([LetterRun.rewind])
  /// moves its tail up to where its head got, so what is drawn goes out
  /// the way it came in, from wherever it is.
  const LetterEffect.drawn(this.look, {this.timing = const Stagger()})
    : leaves = LetterLeave.drawnOff;

  /// All [effects] at the same time, later ones on top, with the timing of
  /// the first.
  factory LetterEffect.all(List<LetterEffect> effects) =>
      effects.reduce((all, effect) => all & effect);

  /// [effects] one after another, each taking an equal part of the run,
  /// with the timing of the first.
  factory LetterEffect.sequence(List<LetterEffect> effects) {
    final part = 1 / effects.length;
    return LetterEffect.all([
      for (final (index, effect) in effects.indexed)
        effect.during(index * part, (index + 1) * part),
    ]);
  }

  // Entrances: hidden at 0, at rest at 1.

  /// Grows the letter from nothing, past its size and back; a larger
  /// [overshoot] grows it further past.
  factory LetterEffect.pop({double overshoot = 2.5}) =>
      LetterEffect((letter, t) {
        if (t <= 0) return const LetterLook(opacity: 0);
        final back = t - 1;
        final grow =
            1 + (overshoot + 1) * back * back * back + overshoot * back * back;
        return LetterLook(scale: grow, opacity: (t * 4).clamp(0.0, 1.0));
      });

  /// Rises the letter into place from [distance] em below.
  factory LetterEffect.rise({double distance = 0.6}) =>
      LetterEffect.slideIn(from: Offset(0, distance));

  /// Drops the letter into place from [distance] em above, bouncing as it
  /// lands.
  factory LetterEffect.drop({double distance = 1.2}) =>
      LetterEffect((letter, t) {
        final fall = Curves.bounceOut.transform(t);
        return LetterLook(
          offset: Offset(0, -distance * (1 - fall)),
          opacity: (t * 5).clamp(0.0, 1.0),
        );
      });

  /// Slides the letter into place from [from] em away. The letters take
  /// their turns from the side they come from ([LetterOrder.from]):
  /// sliding in from the left, the leftmost letter starts first; from the
  /// right, the last letter; rising from below, one by one from the first.
  factory LetterEffect.slideIn({Offset from = const Offset(-1.5, 0)}) =>
      LetterEffect((letter, t) {
        final move = Curves.easeOutCubic.transform(t);
        return LetterLook(
          offset: from * (1 - move),
          opacity: Curves.easeOut.transform((t * 2).clamp(0.0, 1.0)),
        );
      }, timing: Stagger(order: LetterOrder.from(from)));

  /// Brings the letter into focus: it fades in from a blur of [blur] em
  /// and sharpens.
  factory LetterEffect.focusIn({double blur = 0.2}) =>
      LetterEffect((letter, t) {
        final sharp = Curves.easeOutCubic.transform(t);
        return LetterLook(
          blur: blur * (1 - sharp),
          opacity: Curves.easeOut.transform((t * 1.6).clamp(0.0, 1.0)),
        );
      });

  /// Stretches the letter out to its own width on a spring: it comes in
  /// [width] narrower on the font's width axis and [weight] lighter, and
  /// widens and fills out, a little past its own weight and room before it
  /// settles. It claims the room it takes, so the letters after it slide
  /// along as it widens. In a font without a width axis only the weight and
  /// the room change.
  factory LetterEffect.stretch({double width = -15, double weight = -300}) =>
      LetterEffect((letter, t) {
        if (t <= 0) return const LetterLook(opacity: 0);
        final spring = Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
        final left = 1 - spring;
        final em = letter.frame.fontSize;
        return LetterLook(
          width: width * math.max(left, 0),
          weight: weight * left,
          advance: width / 100 * left * letter.box.width / em,
          opacity: (t * 4).clamp(0.0, 1.0),
        );
      });

  /// Shows random characters in place of the letter until its turn ends,
  /// changing [rate] times per run, the last of them to the letter itself;
  /// spaces stay spaces. In a font that is not monospaced each letter's
  /// room eases to the width of the character it shows.
  factory LetterEffect.decode({
    int rate = 12,
    String characters = _noiseCharacters,
  }) {
    final scramble = LetterEffect.scramble(rate: rate, characters: characters);
    return LetterEffect((letter, t) {
      if (t >= 1) return LetterLook.rest;
      final look = scramble(letter, t);
      if (letter.isSpace || t * rate < rate - 1) return look;
      return LetterLook(
        glyph: letter.char,
        glyphFrom: look.glyphFrom,
        glyphChange: look.glyphChange,
      );
    });
  }

  // Emphasis: at rest at 0 and at 1.

  /// Hops the letter up [height] em and lets it fall back, as a ball does.
  factory LetterEffect.bounce({double height = 0.45}) =>
      LetterEffect((letter, t) {
        final hop = 4 * t * (1 - t);
        // A little squash on the way up and on landing gives it weight.
        final squash = t < 0.12 || t > 0.88 ? 0.94 : 1.0;
        return LetterLook(
          offset: Offset(0, -height * hop),
          scale: t <= 0 || t >= 1 ? 1 : squash,
        );
      });

  /// Shakes the letter sideways [times] times by up to [amplitude] em,
  /// dying down, as a head shaking no.
  factory LetterEffect.shake({double amplitude = 0.22, int times = 4}) =>
      LetterEffect(
        (letter, t) => LetterLook(
          offset: Offset(
            amplitude * math.sin(2 * math.pi * times * t) * (1 - t),
            0,
          ),
        ),
        timing: Stagger.together,
      );

  /// Tips the letter left and right, dying down.
  factory LetterEffect.wobble({double angle = 0.25, int times = 2}) =>
      LetterEffect(
        (letter, t) => LetterLook(
          rotation: angle * math.sin(2 * math.pi * times * t) * (1 - t),
        ),
      );

  /// Washes [color] (the accent by default) over the letter and off again,
  /// as a band of light [width] em wider than a letter that sweeps over
  /// the range: one letter is in full colour and its neighbours partly, so
  /// the colour flows through a word instead of jumping letter to letter.
  factory LetterEffect.shimmer({Color? color, double width = 2}) =>
      LetterEffect((letter, t) {
        final lit = math.sin(math.pi * t.clamp(0.0, 1.0));
        return LetterLook(
          tint: (color ?? letter.tokens.accent).withValues(alpha: lit * lit),
        );
      }, timing: Sweep(curve: Curves.easeInOutSine, soft: width));

  /// How a letter looks while a [TypingWrites.overwrite] typing writes it
  /// over an old one: it turns [color] (the accent by default) and [weight]
  /// lighter as the front comes, most of all when the front reaches it and
  /// the glyph turns ([TypedLetters.overwriteTurn]), and the colour and
  /// weight then shimmer out behind the front. A typing whose span covers
  /// a few letters draws the colour as a soft band trailing the front.
  factory LetterEffect.overwrite({Color? color, double weight = 150}) =>
      LetterEffect((letter, t) {
        const turn = TypedLetters.overwriteTurn;
        if (t <= 0 || t >= 1) return LetterLook.rest;
        final lit = t < turn
            ? math.sin(math.pi / 2 * t / turn)
            : math
                  .pow(math.cos(math.pi / 2 * (t - turn) / (1 - turn)), 2)
                  .toDouble();
        return LetterLook(
          tint: (color ?? letter.tokens.accent).withValues(alpha: lit),
          weight: -weight * lit,
        );
      });

  /// Grows the range [scale] times and back, standing on its baseline and
  /// claiming the room it takes, so the rest of the line moves aside.
  factory LetterEffect.pulse({double scale = 1.3}) => LetterEffect(
    (letter, t) => _grown(letter, 1 + (scale - 1) * math.sin(math.pi * t)),
    timing: Stagger.together,
  );

  /// Makes the letter heavier by [weight] and lighter again.
  factory LetterEffect.boldPulse({double weight = 300}) => LetterEffect(
    (letter, t) => LetterLook(weight: weight * math.sin(math.pi * t)),
  );

  // Changes: at rest at 0, changed at 1, and they stay.

  /// Paints the letter in [color], the accent by default.
  factory LetterEffect.recolor({Color? color, Curve curve = calm}) =>
      LetterEffect._eased(
        curve,
        (letter, t) => LetterLook(
          tint: (color ?? letter.tokens.accent).withValues(alpha: t),
        ),
      );

  /// Paints the letters from [from] at the first to [to] at the last, by
  /// default from the first colour of the slide's shapes to the third.
  factory LetterEffect.gradient({Color? from, Color? to, Curve curve = calm}) =>
      LetterEffect._eased(curve, (letter, t) {
        final start = from ?? letter.tokens.shape(0);
        final end = to ?? letter.tokens.shape(2);
        return LetterLook(
          tint: Color.lerp(start, end, letter.along)!.withValues(alpha: t),
        );
      });

  /// Takes the letter's tint through the colours [colors] gives for the
  /// slide's theme, in turn: the first at 0 and the last at 1, on straight
  /// lines in the OKLab colour space ([rampOklab]). Colours made from the
  /// theme's ink and surface go from light to dark in a light theme and
  /// from dark to light in a dark one. The last colour stays.
  factory LetterEffect.ramp(
    List<Color> Function(SlideTheme tokens) colors, {
    Curve curve = Curves.linear,
  }) => LetterEffect._eased(
    curve,
    (letter, t) => LetterLook(tint: rampOklab(colors(letter.tokens), t)),
  );

  /// Grows the range [scale] times, standing on its baseline as a larger
  /// text does, and claiming the room it takes, so the rest of the line
  /// moves aside: one word that grows for emphasis.
  factory LetterEffect.grow({
    double scale = 1.25,
    Curve curve = Curves.easeOutBack,
  }) => LetterEffect._eased(
    curve,
    (letter, t) => _grown(letter, 1 + (scale - 1) * t),
    timing: Stagger.together,
  );

  /// Makes the letter heavier by [weight].
  factory LetterEffect.embolden({double weight = 300, Curve curve = calm}) =>
      LetterEffect._eased(curve, (letter, t) => LetterLook(weight: weight * t));

  /// Fades the letter to [opacity], so the rest stands out.
  factory LetterEffect.dim({double opacity = 0.3, Curve curve = calm}) =>
      LetterEffect._eased(
        curve,
        (letter, t) => LetterLook(opacity: 1 - (1 - opacity) * t),
        timing: Stagger.together,
      );

  /// Lights the letter with a glow of [color] (the accent by default) that
  /// reaches [radius] em.
  factory LetterEffect.glow({
    Color? color,
    double radius = 0.3,
    Curve curve = calm,
  }) => LetterEffect._eased(
    curve,
    (letter, t) => LetterLook(
      glows: [
        LetterGlow(
          (color ?? letter.tokens.accent).withValues(alpha: t),
          radius: radius,
        ),
      ],
    ),
    timing: Stagger.together,
  );

  /// Draws a marker fill behind the range, growing from its left edge, in
  /// [color], in shape colour [shape] of the slide's theme
  /// ([SlideContrast.shape]), or in the theme's accent.
  factory LetterEffect.highlight({Color? color, int? shape}) {
    assert(color == null || shape == null, "Give a colour or a shape colour");
    return LetterEffect._mark(
      LetterMarkKind.highlight,
      (letter) =>
          (color ??
                  (shape == null
                      ? letter.tokens.accent
                      : letter.tokens.shape(shape)))
              .withValues(alpha: 0.3),
    );
  }

  /// Draws a line under the range, growing from its left edge, in the
  /// line [style].
  factory LetterEffect.underline({
    Color? color,
    TextDecorationStyle style = TextDecorationStyle.solid,
  }) => LetterEffect._mark(
    LetterMarkKind.underline,
    (letter) => color ?? letter.tokens.accent,
    style: style,
  );

  /// Draws a line through the range in the line [style], in [color] or the
  /// colour of the text. It grows from its left edge as a pen strikes a
  /// word out: at speed from the start, slowing into its end, by [curve].
  factory LetterEffect.strike({
    Color? color,
    TextDecorationStyle style = TextDecorationStyle.solid,
    Curve curve = Curves.easeOutCubic,
  }) => LetterEffect._mark(
    LetterMarkKind.strike,
    (letter) => color,
    style: style,
    curve: curve,
  );

  /// Counts the number its digits write up from [from], as the rolling
  /// digits of a counter do: at 0 it shows [from], at 1 the number itself,
  /// and on the way every number in between, easing by [curve] (quick at
  /// first, the last numbers clicking into place).
  ///
  /// Each digit rolls up in its own slot (see [LetterLook.roll]), and a
  /// digit turns while the digits after it roll over from nine to zero, as
  /// on an odometer. A leading digit the number has not reached yet shows
  /// nothing; the number grows to the left as it reaches it. At either end
  /// every digit stands still in its place.
  ///
  /// Run it on the digits of one number (such as [LetterRange.digits]);
  /// other letters rest.
  factory LetterEffect.count({
    int from = 0,
    Curve curve = Curves.easeOutQuart,
  }) => LetterEffect._eased(curve, (letter, t) {
    final range = letter.range;
    final digits = StringBuffer();
    var place = 0;
    for (final (rangeIndex, index) in range.indices.indexed) {
      final char = range.frame.letters[index];
      if (int.tryParse(char) == null) continue;
      digits.write(char);
      if (rangeIndex > letter.rangeIndex) place++;
    }
    if (int.tryParse(letter.char) == null) return LetterLook.rest;
    final target = int.parse(digits.toString());
    final value = from + (target - from) * t;
    final unit = math.pow(10, place).toDouble();
    // The count this digit and the ones before it show, and how far it
    // has turned on to the next: only while every later digit rolls over.
    final shown = (value / unit).floor();
    final turn = (value - shown * unit - (unit - 1)).clamp(0.0, 1.0);
    String digit(int count) => count == 0 && place > 0 ? " " : "${count % 10}";
    if (turn <= 0) return LetterLook(glyph: digit(shown));
    return LetterLook(
      glyph: digit(shown + 1),
      glyphFrom: digit(shown),
      glyphChange: turn,
      roll: 1,
    );
  }, timing: Stagger.together);

  /// Shows a random character in place of the letter, a new one [rate]
  /// times per run or per cycle; spaces stay spaces. Run it on a loop and
  /// it keeps changing until a later [LetterEffect.settle] puts the letter
  /// back. In a font that is not monospaced each letter's room eases to the
  /// width of the new character over most of its step.
  factory LetterEffect.scramble({
    int rate = 12,
    String characters = _noiseCharacters,
  }) => LetterEffect((letter, t) {
    if (letter.isSpace) return LetterLook.rest;
    final at = t * rate;
    final step = at.floor();
    String pick(int step) {
      final noise = letterNoise(letter.index, step, 1);
      return characters[(noise * characters.length).floor() %
          characters.length];
    }

    return LetterLook(
      glyph: pick(step),
      glyphFrom: pick(step - 1),
      glyphChange: Curves.easeOut.transform(((at - step) / 0.8).clamp(0, 1)),
    );
  });

  /// Shows the letter itself from its turn on, over any glyph an earlier
  /// track draws in its place: what makes a scrambled text settle, letter
  /// by letter in turn. The letter locks at once at its turn; its room
  /// eases from the width of the glyph it replaces to its own over the
  /// rest of its turn.
  factory LetterEffect.settle() => LetterEffect(
    (letter, t) => t <= 0
        ? LetterLook.rest
        : LetterLook(
            glyph: letter.char,
            glyphChange: Curves.easeOut.transform(t),
          ),
    timing: const Stagger(spread: 0.92),
  );

  // Loops: t counts cycles.

  /// Moves the letter up and down [height] em once a cycle.
  factory LetterEffect.wave({double height = 0.2}) => LetterEffect(
    (letter, t) =>
        LetterLook(offset: Offset(0, -height * math.sin(2 * math.pi * t))),
  );

  /// Spreads the letters apart by [spread] of their distance and back once
  /// a cycle, as a breath goes ([breath]): in slowly, a short hold, out
  /// more slowly still, and a rest before the next.
  factory LetterEffect.breathe({double spread = 0.12}) => LetterEffect(
    (letter, t) =>
        LetterLook(offset: Offset(letter.fromCentre * spread * breath(t), 0)),
  );

  /// A glow that keeps moving: once a cycle it goes round [colors] (by
  /// default the accent and a hue next to it) on a smooth path in OKLab,
  /// and its reach of [radius] em swells by [sway] and back. Run it on a
  /// [LetterLoop] with a phase, so letters a part of a cycle apart glow in
  /// a gradient that drifts along the text; the loop's amount brings it in
  /// and takes it away.
  factory LetterEffect.shiftingGlow({
    List<Color>? colors,
    double radius = 0.3,
    double sway = 0.2,
  }) => LetterEffect((letter, t) {
    final accent = letter.tokens.accent;
    final stops = colors ?? [accent, rotateHue(accent, 1.1)];
    return LetterLook(
      glows: [
        LetterGlow(
          smoothOklab(stops, t % 1),
          radius: radius * (1 + sway * math.sin(2 * math.pi * t)),
        ),
      ],
    );
  });

  /// Takes the letter through [colors] and back to the first once a cycle,
  /// by default the colours of the slide's shapes, on a smooth path through
  /// them in a perceptual colour space, so no colour turns a corner or goes
  /// muddy on the way to the next. Letters a part of a cycle apart show a
  /// gradient that drifts along the text.
  factory LetterEffect.cycle({List<Color>? colors}) =>
      LetterEffect((letter, t) {
        final stops = colors ?? letter.tokens.shapes;
        return LetterLook(tint: smoothOklab(stops, t % 1));
      });

  /// Holds the letter in [color] (the accent by default) with a gentle
  /// life: once a cycle its hue sways [sway] radians away and back, at the
  /// same lightness and colourfulness, so it never fades and reads as well
  /// at any moment. Run it on a [LetterLoop] with a phase, so the colour
  /// drifts along a held highlight; a [LetterEffect.ramp] to the ink after
  /// it washes the highlight off.
  factory LetterEffect.drift({Color? color, double sway = 0.35}) =>
      LetterEffect(
        (letter, t) => LetterLook(
          tint: rotateHue(
            color ?? letter.tokens.accent,
            sway * (1 - math.cos(2 * math.pi * t)) / 2,
          ),
        ),
      );

  /// Turns the letter all the way round the colour wheel once a cycle, at
  /// the lightness and colourfulness of [color] (the accent by default), so
  /// every hue stands out equally.
  factory LetterEffect.hues({Color? color}) => LetterEffect(
    (letter, t) => LetterLook(
      tint: rotateHue(color ?? letter.tokens.accent, (t % 1) * 2 * math.pi),
    ),
  );

  /// A change that eases by [curve]: [lookAt] sees the eased time.
  factory LetterEffect._eased(
    Curve curve,
    LookAt lookAt, {
    LetterTiming timing = const Stagger(),
  }) => LetterEffect(
    (letter, t) => lookAt(letter, curve.transform(t.clamp(0.0, 1.0))),
    timing: timing,
  );

  /// A mark drawn from its tail to its head as far as the letter's time
  /// says, run as a sweep whose front eases by [curve], so the marks of a
  /// range grow as one. Taken away, its left edge sweeps onto its right
  /// edge, so it moves from left to right both ways.
  factory LetterEffect._mark(
    LetterMarkKind kind,
    Color? Function(Letter letter) color, {
    TextDecorationStyle style = TextDecorationStyle.solid,
    Curve curve = calm,
  }) => LetterEffect.drawn((letter, tail, head) {
    if (head <= tail) return LetterLook.rest;
    return LetterLook(
      marks: [
        LetterMark(
          kind,
          from: tail,
          to: head,
          color: color(letter),
          style: style,
        ),
      ],
    );
  }, timing: Sweep(curve: curve));

  /// The curve changes and sweeps ease by unless they are given another: a
  /// calm start and a calm landing.
  static const Curve calm = Curves.easeInOutCubic;

  /// How the letter looks with the part of the run from a tail to a head
  /// shown. An effect that [leaves] backwards depends only on how far the
  /// head is ahead of the tail.
  final LookBetween look;

  /// How a run shares its time between the letters, unless the run gives
  /// another timing.
  final LetterTiming timing;

  /// How a run takes the effect away. Effects combine it: an effect made
  /// of a drawn one and others is drawn too, and the others show as far as
  /// the head is ahead of the tail, so they go out with the drawn one,
  /// letter by letter. A [reversed] effect plays backwards.
  final LetterLeave leaves;

  /// Shows the letter as soon as its turn comes, as typing does.
  static final appear = LetterEffect(
    (letter, t) => t > 0 ? LetterLook.rest : const LetterLook(opacity: 0),
  );

  /// Fades the letter in.
  static final fadeIn = LetterEffect(
    (letter, t) => LetterLook(opacity: Curves.easeOut.transform(t)),
  );

  /// Turns the letter into place from a quarter turn, as a card does.
  static final spinIn = LetterEffect((letter, t) {
    final turn = Curves.easeOutBack.transform(t);
    return LetterLook(
      rotation: (1 - turn) * -math.pi / 2,
      scale: 0.4 + 0.6 * turn,
      opacity: (t * 3).clamp(0.0, 1.0),
    );
  });

  static const _noiseCharacters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#%&*+=?";

  /// The look of [letter] at time [t]: played from 0 to [t].
  LetterLook call(Letter letter, double t) => look(letter, 0, t);

  /// This effect with its time changed by [time]: the time of both ends of
  /// a drawn effect, and the time it shows for one that plays backwards.
  LetterEffect _map(double Function(double t) time) => LetterEffect._(
    switch (leaves) {
      LetterLeave.backwards => (letter, tail, head) => look(
        letter,
        0,
        time(head - tail),
      ),
      LetterLeave.drawnOff => (letter, tail, head) => look(
        letter,
        time(tail),
        time(head),
      ),
    },
    timing: timing,
    leaves: leaves,
  );

  /// This effect with [change] applied to every look it gives.
  LetterEffect _changed(
    LetterLook Function(Letter letter, LetterLook look) change,
  ) => LetterEffect._(
    (letter, tail, head) => change(letter, look(letter, tail, head)),
    timing: timing,
    leaves: leaves,
  );

  /// This effect run with [timing] instead of its own.
  LetterEffect timed(LetterTiming timing) =>
      LetterEffect._(look, timing: timing, leaves: leaves);

  /// Both effects at the same time, [other] composed on top of this one
  /// (see [LetterLook.then]), with this effect's timing. It is drawn off
  /// ([LetterLeave.drawnOff]) when either is.
  LetterEffect operator &(LetterEffect other) => LetterEffect._(
    (letter, tail, head) =>
        look(letter, tail, head).then(other.look(letter, tail, head)),
    timing: timing,
    leaves:
        leaves == LetterLeave.drawnOff || other.leaves == LetterLeave.drawnOff
        ? LetterLeave.drawnOff
        : LetterLeave.backwards,
  );

  /// This effect squeezed into the part of the run from [begin] to [end]:
  /// before [begin] it shows its first look, after [end] its last.
  LetterEffect during(double begin, double end) =>
      _map((t) => ((t - begin) / (end - begin)).clamp(0.0, 1.0));

  /// This effect in the first part of the run, up to [at], and [next] in
  /// the rest. This effect keeps its last look while [next] runs.
  LetterEffect then(LetterEffect next, {double at = 0.5}) =>
      during(0, at) & next.during(at, 1);

  /// This effect played backwards: an entrance becomes an exit. A run
  /// takes it away by playing it forwards again ([LetterLeave.backwards]).
  LetterEffect get reversed =>
      LetterEffect((letter, t) => this(letter, 1 - t), timing: timing);

  /// This effect with its time eased by [curve].
  LetterEffect curved(Curve curve) =>
      _map((t) => curve.transform(t.clamp(0.0, 1.0)));

  /// This effect as far as [amount] from rest (see [LetterLook.mix]).
  LetterEffect mix(double amount) =>
      _changed((letter, look) => look.mix(amount));

  /// This effect on the letters that pass [test]; the others rest.
  LetterEffect only(bool Function(Letter letter) test) =>
      _changed((letter, look) => test(letter) ? look : LetterLook.rest);

  /// A letter drawn [scale] times its size in room [scale] times as wide,
  /// moved so its baseline stays where it is: it is scaled around its
  /// centre, which a larger letter keeps as far above the baseline as it
  /// is larger.
  static LetterLook _grown(Letter letter, double scale) {
    final em = letter.frame.fontSize;
    final baseline = letter.frame.baselines[letter.line];
    return LetterLook(
      scale: scale,
      advance: (scale - 1) * letter.box.width / em,
      offset: Offset(0, (1 - scale) * (baseline - letter.box.center.dy) / em),
    );
  }
}

/// How full a breath is at [cycle], counted in breaths, from 0 (empty) to
/// 1 (full): it breathes in over [inhale] of a breath, slow at both ends,
/// holds for [hold], breathes out over [exhale], slower than it came in,
/// and rests empty for the rest of the breath.
double breath(
  double cycle, {
  double inhale = 0.36,
  double hold = 0.1,
  double exhale = 0.46,
}) {
  assert(inhale + hold + exhale <= 1, "A breath fits in its cycle");
  final at = cycle % 1;
  if (at < inhale) return Curves.easeInOutSine.transform(at / inhale);
  if (at < inhale + hold) return 1;
  final out = (at - inhale - hold) / exhale;
  if (out < 1) return 1 - Curves.easeInOutSine.transform(out);
  return 0;
}

/// The colour at [position] (0 to 1) of a path through [stops] in turn, on
/// straight lines in the OKLab colour space: the first stop at 0, the last
/// at 1, the others evenly between. Alpha goes along in a straight line.
Color rampOklab(List<Color> stops, double position) {
  if (stops.length == 1) return stops.single;
  final at = position.clamp(0.0, 1.0) * (stops.length - 1);
  final index = math.min(at.floor(), stops.length - 2);
  final from = _Oklab.of(stops[index]);
  final to = _Oklab.of(stops[index + 1]);
  final t = at - index;
  double lerp(double a, double b) => a + (b - a) * t;
  return _Oklab(
    lerp(from.l, to.l),
    lerp(from.a, to.a),
    lerp(from.b, to.b),
    lerp(from.alpha, to.alpha),
  ).color;
}

/// The colour at [position] (0 to 1, round) of a closed, smooth path
/// through [stops] in the OKLab colour space: a Catmull-Rom spline, so it
/// passes every stop without turning a corner.
Color smoothOklab(List<Color> stops, double position) {
  final count = stops.length;
  final at = (position % 1) * count;
  final index = at.floor();
  final t = at - index;
  _Oklab stop(int offset) => _Oklab.of(stops[(index + offset) % count]);
  final p0 = stop(-1 + count);
  final p1 = stop(0);
  final p2 = stop(1);
  final p3 = stop(2);
  double spline(double a, double b, double c, double d) =>
      0.5 *
      (2 * b +
          (-a + c) * t +
          (2 * a - 5 * b + 4 * c - d) * t * t +
          (-a + 3 * b - 3 * c + d) * t * t * t);
  return _Oklab(
    spline(p0.l, p1.l, p2.l, p3.l),
    spline(p0.a, p1.a, p2.a, p3.a),
    spline(p0.b, p1.b, p2.b, p3.b),
    spline(p0.alpha, p1.alpha, p2.alpha, p3.alpha),
  ).color;
}

/// [color] with its hue turned by [angle] radians in the OKLCh colour
/// space, keeping its lightness and colourfulness.
Color rotateHue(Color color, double angle) {
  final lab = _Oklab.of(color);
  final chroma = math.sqrt(lab.a * lab.a + lab.b * lab.b);
  final hue = math.atan2(lab.b, lab.a) + angle;
  return _Oklab(
    lab.l,
    chroma * math.cos(hue),
    chroma * math.sin(hue),
    lab.alpha,
  ).color;
}

/// How far apart [a] and [b] look: their distance in the OKLab colour
/// space, about 0.02 for a difference the eye just sees and 1 from black
/// to white. Alpha is left out.
double oklabDistance(Color a, Color b) {
  final from = _Oklab.of(a);
  final to = _Oklab.of(b);
  final l = from.l - to.l;
  final da = from.a - to.a;
  final db = from.b - to.b;
  return math.sqrt(l * l + da * da + db * db);
}

/// A colour in the OKLab colour space (Björn Ottosson, 2020).
class _Oklab {
  const _Oklab(this.l, this.a, this.b, this.alpha);

  factory _Oklab.of(Color color) {
    double linear(double channel) => channel <= 0.04045
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
    final r = linear(color.r);
    final g = linear(color.g);
    final b = linear(color.b);
    final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return _Oklab(
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
      color.a,
    );
  }

  final double l;
  final double a;
  final double b;
  final double alpha;

  /// The colour in sRGB, each channel clamped into its range.
  Color get color {
    final lp = l + 0.3963377774 * a + 0.2158037573 * b;
    final mp = l - 0.1055613458 * a - 0.0638541728 * b;
    final sp = l - 0.0894841775 * a - 1.2914855480 * b;
    final ll = lp * lp * lp;
    final mm = mp * mp * mp;
    final ss = sp * sp * sp;
    double gamma(double channel) {
      final value = channel <= 0.0031308
          ? 12.92 * channel
          : 1.055 * math.pow(channel, 1 / 2.4) - 0.055;
      return value.clamp(0.0, 1.0);
    }

    return Color.from(
      alpha: alpha.clamp(0.0, 1.0),
      red: gamma(4.0767416621 * ll - 3.3077115913 * mm + 0.2309699292 * ss),
      green: gamma(-1.2684380046 * ll + 2.6097574011 * mm - 0.3413193965 * ss),
      blue: gamma(-0.0041960863 * ll - 0.7034186147 * mm + 1.7076259010 * ss),
    );
  }

  static double _cbrt(double value) => value < 0
      ? -math.pow(-value, 1 / 3).toDouble()
      : math.pow(value, 1 / 3).toDouble();
}
