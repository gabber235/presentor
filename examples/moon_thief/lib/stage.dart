import "dart:math" as math;

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:moon_thief/art.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/look.dart";
import "package:presentor/presentor.dart";

/// Who the visitor accused on this visit to the lineup.
final guess = Signal<Guest?>.constant(null, debugLabel: "guess");

/// Whether the visitor asked for less motion. Every move then takes no
/// time, so poses swap, and nothing drifts while a slide waits.
final still = Signal.constant(false, debugLabel: "still");

/// Seconds of night: the stars, the flags and the sea move by it.
final night = ClockSignal(debugLabel: "night");

extension Pace on AnimationRef {
  /// How long a move that is written to take [time] takes for this
  /// visitor.
  Duration pace(Duration time) =>
      presentor.reducesMotion ? Duration.zero : time;
}

/// A move a touch starts, which takes [time] unless the visitor asked for
/// less motion.
Script touched(Duration time, Script Function(Duration time) move) =>
    act((tx) => move(tx.read(still) ? Duration.zero : time));

/// A slide of the talk: it fills the page itself, keeps moving while it
/// waits, and its page fades in over the one before.
abstract class Scene extends Slide {
  const Scene();

  @override
  bool get hasFooter => false;

  @override
  bool get movesWhileWaiting => true;

  /// What the cast does while the page turns in.
  List<Script> entrance(AnimationRef ref) => const [];

  @override
  Turn turn(AnimationRef ref) =>
      Turn.fade(duration: ref.pace(500.ms), beside: entrance(ref));
}

extension Showing on BuildContext {
  /// The presentation this page plays in, or null in a still picture.
  Presentor? get show => Presentation.maybePresentorOf(this);
}

/// Where the moon hangs over the house.
final moonSky = Slot("moon in the sky");

/// Where the moon sits on its stand.
final moonStand = Slot("moon on its stand");

/// Where the moon hangs over the paper sea.
final moonSea = Slot("moon over the sea");

/// How far the moon's string shows, from 0 to 1.
final moonString = Signal.constant(0.0, debugLabel: "moon string");

/// The brass moon.
final moon = BoxActor("moon", moonSky, (context) => const _MoonView());

class _MoonView extends ConsumerWidget {
  const _MoonView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final string = ref.watch(moonString);
    final sway = ref.watch(still) ? 0.0 : math.sin(ref.watch(night) * 0.9);
    return Cutout(
      design: moonDesign,
      state: (string, sway),
      paint: (canvas) {
        canvas
          ..save()
          ..translate(0, -130)
          ..rotate(sway * 0.035)
          ..translate(0, 130);
        if (string > 0) {
          canvas.drawLine(
            const Offset(20, -112),
            Offset(20, -112 - 2600 * string),
            Paint()
              ..color = Tint.brass
              ..strokeWidth = 3,
          );
        }
        paintMoon(canvas);
        canvas.restore();
      },
    );
  }
}

/// Where the photograph is held up to look at.
final printHeld = Slot("print held up");

/// Where the photograph waits in the corner of a page.
final printCorner = Slot("print in the corner");

/// Where the photograph leaves the camera.
final printCamera = Slot("print from the camera");

/// How far the holder's thumb covers the photograph, from 0 to 1.
final thumb = Signal.constant(0.0, debugLabel: "thumb");

/// How close the photograph's [detail] is brought, from 0 to 1.
final closeUp = Signal.constant(0.0, debugLabel: "close up");

/// The point of the photograph that is brought close.
final detail = Signal.constant(photoStar, debugLabel: "detail");

/// How the photograph is turned, in radians.
final printTilt = Signal.constant(0.0, debugLabel: "print tilt");

/// What a screen reader says the photograph shows.
const photoLabel =
    "A figure in a mask with two long upright ears lifts the crescent from "
    "the star stand.";

/// The photograph of the theft.
final photo = BoxActor("photo", printCamera, (context) => const _PhotoView());

class _PhotoView extends ConsumerWidget {
  const _PhotoView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final covered = ref.watch(thumb);
    final close = ref.watch(closeUp);
    final near = Rect.fromCenter(
      center: ref.watch(detail),
      width: photoDesign.width / 2.6,
      height: photoDesign.height / 2.6,
    );
    return Opacity(
      opacity: 1 - ref.watch(opened),
      child: Transform.rotate(
        angle: ref.watch(printTilt) * (1 - close),
        child: Cutout(
          design: Rect.lerp(photoDesign, near, close)!,
          state: (covered, close, near),
          paint: (canvas) {
            paintPhoto(canvas);
            if (covered <= 0) return;
            canvas.placed(
              Offset(-330 - 620 * (1 - covered), -60 + 1100 * (1 - covered)),
              turn: 9.degrees + (1 - covered) * 0.5,
              () => paintThumb(canvas),
            );
          },
        ),
      ),
    );
  }
}

/// What moves in the frame of one guest.
class Sitter {
  Sitter(this.guest)
    : turned = Signal.constant(0.0, debugLabel: "${guest.name} turned"),
      smile = Signal.constant(0.0, debugLabel: "${guest.name} smile"),
      gaze = Signal.constant(Offset.zero, debugLabel: "${guest.name} gaze"),
      flower = Signal.constant(0.0, debugLabel: "${guest.name} flower"),
      askew = Signal.constant(1.0, debugLabel: "${guest.name} askew"),
      ears = Signal.constant(0.0, debugLabel: "${guest.name} ears"),
      bow = Signal.constant(0.0, debugLabel: "${guest.name} bow"),
      wall = Slot("${guest.name} on the wall"),
      witness = Slot("${guest.name} at the interview"),
      row = Slot("${guest.name} in the row"),
      proof = Slot("${guest.name} at the reveal") {
    frame = BoxActor(guest.name, wall, (context) => _SitterView(this));
  }

  /// Whose frame it is.
  final Guest guest;

  /// How far the frame has turned on its pin, from its face (0) to its
  /// engraved back (1).
  final Signal<double> turned;

  /// See [Face.smile].
  final Signal<double> smile;

  /// See [Face.gaze].
  final Signal<Offset> gaze;

  /// See [Face.flower].
  final Signal<double> flower;

  /// See [Face.askew].
  final Signal<double> askew;

  /// See [Face.ears].
  final Signal<double> ears;

  /// How far the frame tips over, in radians: a bow.
  final Signal<double> bow;

  /// Where the frame hangs under the masks.
  final Slot wall;

  /// Where the frame hangs while this guest answers.
  final Slot witness;

  /// Where the frame hangs among the suspects.
  final Slot row;

  /// Where the masks are tried on this guest.
  final Slot proof;

  /// The frame itself.
  late final BoxActor frame;

  /// Puts the frame back as it first hung.
  Script rest(Duration time) => [
    turned(0, time),
    gaze(Offset.zero, time),
    ears(0, time),
    bow(0, time),
    frame.presence(1, time),
  ].all();
}

/// The three frames, by guest.
final sitters = {for (final guest in Guest.values) guest: Sitter(guest)};

class _SitterView extends ConsumerWidget {
  const _SitterView(this.sitter);

  final Sitter sitter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final turned = ref.watch(sitter.turned);
    final back = turned > 0.5;
    final face = Face(
      smile: ref.watch(sitter.smile),
      gaze: ref.watch(sitter.gaze),
      flower: ref.watch(sitter.flower),
      askew: ref.watch(sitter.askew),
      ears: ref.watch(sitter.ears),
    );
    final bow = ref.watch(sitter.bow);
    final spin = Matrix4.identity()
      ..setEntry(3, 2, 0.0011)
      ..rotateZ(MediaQuery.sizeOf(context).upright ? bow.abs() : bow)
      ..rotateY(math.pi * (back ? turned - 1 : turned));
    return Transform(
      transform: spin,
      alignment: Alignment.center,
      child: Cutout(
        design: portraitDesign,
        state: (back, face),
        paint: (canvas) => back
            ? paintPortraitBack(canvas, sitter.guest)
            : paintPortrait(canvas, sitter.guest, face),
      ),
    );
  }
}

/// What moves around one mask of the house.
class Hanging {
  Hanging(this.mask)
    : tied = Signal.constant(0.0, debugLabel: "${mask.name} tied"),
      worn = Signal.constant(0.0, debugLabel: "${mask.name} worn"),
      hook = Slot("${mask.name} on its hook"),
      shelf = Slot("${mask.name} over the frames") {
    plaque = BoxActor("${mask.name} mask", hook, (context) => _MaskView(this));
  }

  /// Which mask it is.
  final Mask mask;

  /// How far its ribbon is tied, from 0 to 1.
  final Signal<double> tied;

  /// How far it left its plaque for a face, from 0 to 1.
  final Signal<double> worn;

  /// Where it hangs when the rules are read.
  final Slot hook;

  /// Where it hangs once the frames are below it.
  final Slot shelf;

  /// The mask on its plaque.
  late final BoxActor plaque;
}

/// The three masks, by kind.
final hangings = {for (final mask in Mask.values) mask: Hanging(mask)};

/// The point in the photograph from which the hare flies to its hook.
final photographedMask = Slot("mask in the print");

/// How much of the silhouette is still in shadow.
final shadow = Signal.constant(0.0, debugLabel: "mask in shadow");

class _MaskView extends ConsumerWidget {
  const _MaskView(this.hanging);

  final Hanging hanging;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worn = ref.watch(hanging.worn);
    final tied = ref.watch(hanging.tied);
    final dark = hanging.mask == photographed ? ref.watch(shadow) : 0.0;
    return Cutout(
      design: Rect.lerp(plaqueDesign, portraitDesign, worn)!,
      state: (worn, tied, dark),
      paint: (canvas) {
        if (worn < 1) {
          canvas.saveLayer(
            null,
            Paint()
              ..color = Colors.white.withValues(alpha: (1 - worn) * (1 - dark)),
          );
          paintPlaque(canvas, tied: tied);
          canvas.restore();
        }
        canvas.placed(
          Offset(0, 20 * (1 - dark) - 5 * worn),
          turn: -11.degrees * dark,
          scale: 1.25 - 0.3 * worn,
          () {
            if (dark < 1) paintMask(canvas, hanging.mask, worn: worn > 0.5);
            if (dark > 0) {
              canvas.drawPath(
                maskOutline(hanging.mask),
                Paint()..color = Tint.ink.withValues(alpha: dark),
              );
            }
          },
        );
      },
    );
  }
}

/// The page every slide stands on: the ink and the gilt
/// frame, with what [builder] lays out between them.
class Theatre extends ConsumerStatefulWidget {
  const Theatre({required this.builder, super.key});

  /// Lays out the slide on a page [size] large.
  final Widget Function(BuildContext context, WidgetRef ref, Size size) builder;

  @override
  ConsumerState<Theatre> createState() => _TheatreState();
}

class _TheatreState extends ConsumerState<Theatre> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final show = context.show;
    if (show == null || show.signals.read(still) == show.reducesMotion) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      show.scripts.play(
        act((tx) {
          tx.set(still, show.reducesMotion);
          return nothing;
        }),
      );
    });
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Tint.ink,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.builder(context, ref, size),
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _GiltPainter()),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Stars in the sky beyond the stage, keeping clear of the cast and type.
class Stars extends ConsumerWidget {
  const Stars({required this.quiet, super.key});

  final List<Rect> quiet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time = ref.watch(still) ? 0.0 : ref.watch(night);
    return RepaintBoundary(
      child: PageArt(
        state: (time, quiet),
        paint: (canvas, size) => paintStars(canvas, size, time, quiet),
      ),
    );
  }
}

class _GiltPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => paintGilt(canvas, size);

  @override
  bool shouldRepaint(_GiltPainter old) => false;
}

/// A drawing that fills the page, in the page's own units.
class PageArt extends StatelessWidget {
  const PageArt({required this.paint, this.state, super.key});

  /// Draws on a page [size] large.
  final void Function(Canvas canvas, Size size) paint;

  /// What the drawing depends on: it is drawn again when this changes.
  final Object? state;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: _PagePainter(paint, state),
      size: Size.infinite,
    ),
  );
}

class _PagePainter extends CustomPainter {
  const _PagePainter(this.paintPage, this.state);

  final void Function(Canvas canvas, Size size) paintPage;
  final Object? state;

  @override
  void paint(Canvas canvas, Size size) => paintPage(canvas, size);

  @override
  bool shouldRepaint(_PagePainter old) => old.state != state;
}

/// Draws the theatre's curtain on a page [size] large: the swags tied
/// back at both wings, and between them the two halves that meet in the
/// middle as far as [drawn], from 0 to 1.
void paintCurtain(Canvas canvas, Size size, {double drawn = 0}) {
  final down = size.height / 1080;
  final half = size.width / 2;
  if (drawn > 0) {
    for (final side in const [1.0, -1.0]) {
      canvas
        ..save()
        ..translate(side < 0 ? size.width : 0, 0)
        ..scale(side * half / 1000, down)
        ..translate(-1000 * (1 - drawn), 0);
      paintDrape(canvas);
      canvas.restore();
    }
  }
  final across = size.unit * (size.upright ? 0.56 : 1);
  for (final side in const [1.0, -1.0]) {
    canvas
      ..save()
      ..translate(side < 0 ? size.width : 0, 0)
      ..scale(side * across, down);
    paintSwag(canvas);
    canvas.restore();
  }
}

/// Something the visitor can touch, click or reach with the keyboard:
/// at least 48 pixels large, named for a screen reader, with a gilt ring
/// while it has the focus.
class Touch extends StatefulWidget {
  const Touch({
    required this.label,
    required this.onTap,
    this.round = false,
    this.marked = false,
    this.focusNode,
    this.onDrag,
    this.onRelease,
    this.child,
    super.key,
  });

  /// Whether it shows its ring without the focus, to say: start here.
  final bool marked;

  /// What a screen reader calls it.
  final String label;

  /// What a touch does, or null while it does nothing.
  final VoidCallback? onTap;

  /// Whether its focus ring is an oval.
  final bool round;

  /// The focus node to use in place of its own.
  final FocusNode? focusNode;

  /// Follows a drag over the object in logical pixels.
  final ValueChanged<Offset>? onDrag;

  /// Releases the object at the end of a drag.
  final VoidCallback? onRelease;

  /// What it shows, if anything: most lie over a drawing.
  final Widget? child;

  @override
  State<Touch> createState() => _TouchState();
}

class _TouchState extends State<Touch> {
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: widget.label,
      onTap: onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: onTap != null,
        focusNode: widget.focusNode,
        mouseCursor: onTap == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => onTap?.call(),
          ),
        },
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onHorizontalDragUpdate: widget.onDrag == null
              ? null
              : (event) => widget.onDrag!(event.delta),
          onHorizontalDragEnd: widget.onRelease == null
              ? null
              : (_) => widget.onRelease!(),
          onVerticalDragUpdate: widget.onDrag == null
              ? null
              : (event) => widget.onDrag!(event.delta),
          onVerticalDragEnd: widget.onRelease == null
              ? null
              : (_) => widget.onRelease!(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: _focused || widget.marked
                  ? ShapeDecoration(
                      shape: widget.round
                          ? const OvalBorder(
                              side: BorderSide(color: Tint.cream, width: 3),
                            )
                          : const StadiumBorder(
                              side: BorderSide(color: Tint.cream, width: 3),
                            ),
                    )
                  : const BoxDecoration(),
              child: widget.child ?? const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

extension Reach on Rect {
  /// This box, grown around its middle until a finger can hit it.
  Rect get reachable => Rect.fromCenter(
    center: center,
    width: math.max(width, 48),
    height: math.max(height, 48),
  );
}

/// Which mask is held against the photograph, or null for none.
final held = Signal<Mask?>.constant(null, debugLabel: "held mask");

/// How far the photograph is opened over the page, from 0 to 1.
final opened = Signal.constant(0.0, debugLabel: "photo opened");

/// How far the held mask has been tried against the photograph, from 0
/// to 1.
final tried = Signal.constant(0.0, debugLabel: "mask tried");

/// Opens the photograph over the page, with [mask] held against it.
Script openPhoto([Mask? mask]) => touched(
  420.ms,
  (time) => [
    held.set(mask),
    tried.set(0),
    opened(1, time, curve: Curves.easeOutCubic),
    if (mask != null) tried(1, time * 1.4),
  ].sequence(),
).keyed("photo");

/// Puts the photograph back in its corner.
Script closePhoto() => touched(
  320.ms,
  (time) =>
      [opened(0, time, curve: Curves.easeInCubic), held.set(null)].sequence(),
).keyed("photo");

/// The photograph kept within reach: it waits at [corner] and a touch
/// opens it over the page at [open], where another touch closes it.
class PhotoDesk extends ConsumerWidget {
  const PhotoDesk({required this.corner, required this.open, super.key});

  /// Where the photograph waits.
  final Rect corner;

  /// Where it lies when opened.
  final Rect open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final show = context.show;
    final amount = ref.watch(opened);
    final mask = ref.watch(held);
    final fit = ref.watch(tried);
    final at = Rect.lerp(corner, open, amount)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fromRect(rect: corner, child: SlotBox(printCorner)),
        Positioned.fromRect(
          rect: corner.reachable,
          child: Touch(
            label: "Look at the photograph. $photoLabel",
            onTap: show == null ? null : () => show.scripts.play(openPhoto()),
          ),
        ),
        if (amount > 0) ...[
          Positioned.fill(
            child: Touch(
              label: "Put the photograph away",
              onTap: show == null
                  ? null
                  : () => show.scripts.play(closePhoto()),
              child: ColoredBox(
                color: Tint.deep.withValues(alpha: 0.72 * amount),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: at,
            child: Transform.rotate(
              angle: ref.watch(printTilt) * (1 - amount) - 3.degrees * amount,
              child: Cutout(
                design: photoDesign,
                state: (mask, fit),
                paint: (canvas) {
                  paintPhoto(canvas);
                  if (mask == null) return;
                  final fits = mask == photographed;
                  final shake = fits
                      ? 0.0
                      : math.sin(fit * math.pi * 4) * 0.09 * (1 - fit);
                  canvas.placed(
                    photoHead,
                    turn: -6.degrees + shake,
                    scale: 1.03,
                    () => canvas.drawPath(
                      maskOutline(mask),
                      Paint()
                        ..color = Color.lerp(
                          Tint.cream,
                          fits ? Tint.brass : Tint.lacquer,
                          fit,
                        )!
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 9
                        ..strokeJoin = StrokeJoin.round,
                    ),
                  );
                  if (fits) {
                    canvas.spark(
                      photoHead + const Offset(-40, -330),
                      70 * math.sin(fit * math.pi),
                      Tint.cream,
                    );
                  }
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}

extension PhotoPlaces on Size {
  /// Where the photograph waits in the corner of a page this large.
  Rect get photoCorner {
    final wide = (upright ? 275 : 212) * unit;
    return Rect.fromLTWH(
      width - wide - (upright ? 65 : 88) * unit,
      72 * unit,
      wide,
      wide * photoDesign.height / photoDesign.width,
    );
  }

  /// Where the photograph lies when it is looked at.
  Rect get photoOpen {
    final wide = upright ? width * 0.95 : math.min(width * 0.62, height * 1.1);
    return Rect.fromCenter(
      center: center(Offset.zero),
      width: wide,
      height: wide * photoDesign.height / photoDesign.width,
    );
  }
}

/// A line of the talk's type, centred in its box and
/// never wider than it.
class Words extends StatelessWidget {
  const Words(
    this.text, {
    required this.style,
    this.shown = 1,
    this.align = Alignment.center,
    this.lineWidth,
    super.key,
  });

  /// The width available for line breaks before scaling the type.
  final double? lineWidth;

  /// The words.
  final String text;

  /// How they are set.
  final TextStyle style;

  /// How far they show, from 0 to 1.
  final double shown;

  /// Where they sit in their box.
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    if (shown <= 0) return const SizedBox.shrink();
    return Opacity(
      opacity: shown.clamp(0, 1),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: align,
        child: SizedBox(
          width: lineWidth,
          child: Text(text, style: style, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
