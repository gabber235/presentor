/// The tap: how fast a queue's transmitter drains it, drawn as scene 7's
/// head and link with a band along the link that widens with the
/// bandwidth the queue gets.
///
/// Using the tap in a scene:
///
/// * `final tap = Tap("dl", base: 100)` makes the signals of one tap;
///   [Tap.base] is the rate drawn as scene 7's plain link, in Mbps.
/// * `QueueView(stage, tap: tap)` draws it; without a tap the view looks
///   exactly as in scene 7. [Tap.shown] fades the band in, [Tap.label]
///   the rate above it, whose digits roll with the rate as on an odometer,
///   [Tap.focus] makes that rate stand out while a scene is about its
///   change, [Tap.noted] and [Tap.noteReveal] bring in the line under it
///   ([Tap.note]) and [Tap.owner] the dish that owns the tap. The whole
///   picture dims while the connection is down ([Tap.down]).
/// * Animate [Tap.rate] to open or close it, and let sends follow it with
///   `queue.pause(tap.gap(ref, base))`, so a wider tap sends more often.
library;

import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The signals of one queue's tap.
class Tap {
  Tap(String name, {this.base = 100, this.note = ""})
    : rate = Signal.constant(base, debugLabel: "${name}_tap_rate"),
      shown = Signal.constant(0.0, debugLabel: "${name}_tap_shown"),
      label = Signal.constant(0.0, debugLabel: "${name}_tap_label"),
      focus = Signal.constant(0.0, debugLabel: "${name}_tap_focus"),
      noted = Signal.constant(0.0, debugLabel: "${name}_tap_note"),
      noteReveal = LetterRun(
        LetterEffect.focusIn(blur: 0.16) & LetterEffect.rise(distance: 0.4),
        timing: const Stagger(spread: 0.6),
        debugLabel: "${name}_tap_note_reveal",
      ),
      owner = Signal.constant(0.0, debugLabel: "${name}_tap_owner"),
      down = Signal.constant(0.0, debugLabel: "${name}_tap_down") {
    rateText = LetterTextProperties(
      _rateRoom,
      tracks: [
        LetterFollow(
          LetterEffect.count(curve: Curves.linear),
          rate,
          time: (mbps) => _clicked(mbps) / _rateTop,
          on: LetterRange.digits,
        ),
      ],
      debugLabel: "$name tap rate",
    );
    noteText = LetterTextProperties(
      note,
      tracks: [noteReveal],
      debugLabel: "$name tap note",
    );
  }

  /// The rate the plain link stands for, in Mbps.
  final double base;

  /// The line shown under the band while [noted] is up.
  final String note;

  /// The bandwidth the queue gets now, in Mbps.
  final Signal<double> rate;

  /// How far the band along the link has faded in.
  final Signal<double> shown;

  /// How far the rate above the band has faded in.
  final Signal<double> label;

  /// How far the rate above the band stands out, from 0 to 1: larger and
  /// in the accent, while a scene is about how it changes.
  final Signal<double> focus;

  /// How far [note] under the band has faded in, as a whole.
  final Signal<double> noted;

  /// The letters of [note] coming in, in reading order: play it as
  /// [noted] comes up.
  final LetterRun noteReveal;

  /// The rate above the band, its digits rolling with [rate], and [note]
  /// under it, as letters.
  late final LetterTextProperties rateText;
  late final LetterTextProperties noteText;

  /// How far the dish that owns the tap has faded in, beside the rate.
  final Signal<double> owner;

  /// How far the connection is down, from 0, a link that carries, to 1, a
  /// broken link. The queue's picture dims with it, and a queue behind a
  /// link that [isDown] sends nothing.
  final Signal<double> down;

  /// Whether the connection is broken: the link carries nothing.
  bool isDown(AnimationRef ref) => ref.read(down) >= 1;

  /// How many times wider than the plain link the tap is now.
  double width(AnimationRef ref) => ref.read(rate) / base;

  /// [every] as it should be at the tap's current rate: [every] at the
  /// base rate, shorter as the tap opens.
  Duration gap(AnimationRef ref, Duration every) => every * (1 / width(ref));
}

/// The rate's text, with room for the largest rate a tap shows; a rate
/// with fewer digits leaves its leading digits blank.
const _rateRoom = "999 Mbps";
const _rateTop = 999.0;

/// [mbps] as the rate's digits show it: each whole number holds, then
/// rolls over to the next in the last [_click] of the way, as a counter's
/// digits click on, so a digit is seldom caught half turned.
double _clicked(double mbps) {
  final whole = mbps.floorToDouble();
  final turn = ((mbps - whole - (1 - _click)) / _click).clamp(0.0, 1.0);
  return whole + Curves.easeInOut.transform(turn);
}

const _click = 0.3;

/// How much larger the rate is drawn in full [Tap.focus].
const _focusScale = 1.4;

/// What a [QueueView] needs to draw one tap at one moment.
@immutable
class TapState {
  const TapState({
    required this.rate,
    required this.base,
    required this.shown,
    required this.label,
    required this.noted,
    required this.owner,
    required this.note,
    required this.rateText,
    required this.noteText,
    this.focus = 0,
    this.down = 0,
  });

  /// How far the rate stands out (see [Tap.focus]).
  final double focus;

  /// The rate and the note as letters (see [Tap.rateText]).
  final LetterTextProperties rateText;
  final LetterTextProperties noteText;

  /// How far the connection is down (see [Tap.down]).
  final double down;

  final double rate;
  final double base;
  final double shown;
  final double label;
  final double noted;
  final double owner;
  final String note;

  /// How many times wider than the plain link the tap is.
  double get width => rate / base;

  /// The height of the band along the link, in slots.
  double get band => 0.2 + 0.2 * width;

  /// How much bigger than in scene 7 the dots on the link are drawn.
  double get dotScale => 1 + 0.2 * (width - 1);

  @override
  bool operator ==(Object other) =>
      other is TapState &&
      other.rate == rate &&
      other.shown == shown &&
      other.label == label &&
      other.noted == noted &&
      other.owner == owner &&
      other.focus == focus &&
      other.down == down &&
      other.rateText == rateText &&
      other.noteText == noteText;

  @override
  int get hashCode =>
      Object.hash(rate, shown, label, noted, owner, focus, down, rateText);
}

extension TapWatch on WidgetRef {
  /// The current state of [tap], rebuilt whenever one of its signals moves.
  TapState watchTap(Tap tap) => TapState(
    rate: watch(tap.rate),
    base: tap.base,
    shown: watch(tap.shown),
    label: watch(tap.label),
    noted: watch(tap.noted),
    owner: watch(tap.owner),
    note: tap.note,
    rateText: tap.rateText,
    noteText: tap.noteText,
    focus: watch(tap.focus),
    down: watch(tap.down),
  );
}

extension TapCanvas on Canvas {
  /// The band along the link from [from] to [to] at height [centerY], for
  /// a queue whose slots are [pitch] apart.
  void drawTapBand(
    TapState tap, {
    required double from,
    required double to,
    required double centerY,
    required double pitch,
    required Color color,
  }) {
    if (tap.shown <= 0) return;
    final half = tap.band * pitch / 2;
    drawRRect(
      RRect.fromLTRBR(
        from,
        centerY - half,
        to,
        centerY + half,
        Radius.circular(half),
      ),
      Paint()..color = color.withValues(alpha: color.a * tap.shown),
    );
  }
}

/// The rate above the tap's band, its note under it and the dish that owns
/// it, for a queue whose link leaves the head at [exit] and whose slots
/// are [pitch] apart.
class TapLabels extends StatelessWidget {
  const TapLabels({
    required this.tap,
    required this.exit,
    required this.centerY,
    required this.pitch,
    super.key,
  });

  final TapState tap;
  final double exit;
  final double centerY;
  final double pitch;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final slide = context.slide;
      final half = tap.band * pitch / 2;
      final size = pitch * 0.36;
      final gap = pitch * 0.18;
      final right = pitch * 0.15;
      final dish = size * 1.3;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          // The rate sits above the far end of the band, the dish before
          // it; both rise as the band widens.
          Positioned(
            right: right,
            // The arcs reach about 0.62 slots above the rail's middle.
            bottom:
                constraints.maxHeight -
                centerY +
                math.max(half, 0.62 * pitch) +
                gap,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: size * 0.3,
              children: [
                if (tap.owner > 0)
                  Opacity(
                    opacity: tap.owner.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale:
                          0.6 + 0.4 * Curves.easeOutCubic.transform(tap.owner),
                      child: CustomPaint(
                        size: Size.square(dish),
                        painter: DishPainter(
                          bowl: slide.shape(1),
                          stand: slide.ink,
                        ),
                      ),
                    ),
                  ),
                Opacity(
                  opacity: tap.label.clamp(0.0, 1.0),
                  // In focus, the rate grows from where it stands on the
                  // band and takes the accent.
                  child: Transform.scale(
                    alignment: Alignment.bottomRight,
                    scale: 1 + (_focusScale - 1) * tap.focus,
                    child: LetterText(
                      properties: tap.rateText,
                      style: slide.code.copyWith(
                        fontSize: size,
                        fontWeight: FontWeight.w700,
                        color: Color.lerp(
                          slide.ink,
                          slide.readable(slide.accent, on: slide.surface),
                          tap.focus,
                        ),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (tap.noted > 0 && tap.note.isNotEmpty)
            Positioned(
              right: right,
              top: centerY + half + gap,
              child: Opacity(
                opacity: tap.noted.clamp(0.0, 1.0),
                child: LetterText(
                  properties: tap.noteText,
                  style: slide.code.copyWith(
                    fontSize: size * 0.8,
                    fontWeight: FontWeight.w700,
                    color: slide.muted,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// A small satellite dish: a bowl tilted towards the sky on a short mast,
/// in the sun colour the deck draws dishes in.
class DishPainter extends CustomPainter {
  DishPainter({required this.bowl, required this.stand});

  final Color bowl;
  final Color stand;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final line = Paint()
      ..color = stand
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.09
      ..strokeCap = StrokeCap.round;
    final centre = Offset(s * 0.46, s * 0.5);
    const tilt = -math.pi / 4;
    final normal = Offset(math.cos(tilt), math.sin(tilt));
    canvas
      ..drawLine(centre, Offset(s * 0.46, s * 0.92), line)
      ..drawLine(Offset(s * 0.26, s * 0.92), Offset(s * 0.66, s * 0.92), line)
      ..drawLine(centre, centre + normal * (s * 0.42), line)
      ..drawCircle(
        centre + normal * (s * 0.42),
        s * 0.07,
        Paint()..color = stand,
      )
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(tilt)
      ..drawArc(
        Rect.fromCenter(center: Offset.zero, width: s * 0.5, height: s * 0.86),
        math.pi / 2,
        math.pi,
        true,
        Paint()..color = bowl,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(DishPainter old) => old.bowl != bowl || old.stand != stand;
}
