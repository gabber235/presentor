import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:moon_thief/art.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/look.dart";
import "package:moon_thief/stage.dart";
import "package:presentor/presentor.dart";

final _gaze = Signal.constant(0.0, debugLabel: "gaze");
final _approach = Signal.constant(0.0, debugLabel: "approach");

/// Moth House at night. Moving a finger or the pointer sideways walks
/// past it; the lit door leads inside.
class HouseSlide extends Scene {
  const HouseSlide();

  @override
  String get id => "House";

  @override
  String get label => "Moth House";

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Widget build(BuildContext context) => const _HousePage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("house", (ref) sync* {
      ref.say(
        "Once a year, three friends come to Moth House in masks. One of "
        "them gets to steal the moon. We get to catch them.",
      );
      ref.set(night.speed, 1.0);
      yield [
        moon.to(moonSky, Duration.zero),
        moon.fadeIn(duration: ref.pace(700.ms)),
      ].sequence();
    });
    yield _approach(1, ref.pace(1300.ms), curve: Curves.easeInOutSine);
  }
}

class _HousePage extends StatelessWidget {
  const _HousePage();

  static const _doorway = Offset(32, 204);

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final upright = size.upright;
      final calm = ref.watch(still);
      final time = calm ? 0.0 : ref.watch(night);
      final gaze = calm ? 0.0 : ref.watch(_gaze);
      final approach = ref.watch(_approach);
      final scale = upright
          ? math.min(0.95 * unit, size.height * 0.00045)
          : unit;
      final titleUnit = upright
          ? math.min(1.31 * unit, size.height * 0.00057)
          : unit;
      final titleTop = upright ? 250 * unit : 236 * unit;
      final origin = upright
          ? Offset(size.width * 0.5, size.height * 0.707)
          : Offset(size.width * 0.692, size.height * 0.628);
      const door = Rect.fromLTRB(-79, 25, 79, 271);
      final onPage = Rect.fromPoints(
        origin + (door.topLeft - Offset(gaze * 30, 0)) * scale,
        origin + (door.bottomRight - Offset(gaze * 30, 0)) * scale,
      );
      final fill =
          1.2 *
          math.max(size.width / (40 * scale), size.height / (130 * scale));
      final zoom = math.exp(math.log(fill) * approach);
      final lens = Offset.lerp(
        origin + _doorway * scale,
        size.center(Offset.zero),
        approach,
      )!;
      final moonBox = upright
          ? Rect.fromCenter(
              center: Offset(size.width * 0.8, 215 * unit),
              width: 230 * unit,
              height: 214 * unit,
            )
          : Rect.fromCenter(
              center: Offset(size.width * 0.4625, 171 * unit),
              width: 249 * unit,
              height: 231 * unit,
            );
      final show = context.show;
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerHover: (event) => ref.set(
          _gaze,
          (event.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        ),
        onPointerMove: (event) => ref.set(
          _gaze,
          (event.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Stars(
              quiet: [
                Rect.fromLTWH(
                  upright ? size.width * 0.055 : 90 * unit,
                  titleTop - 20 * unit,
                  upright ? size.width * 0.89 : 740 * unit,
                  700 * titleUnit,
                ),
                moonBox.inflate(20 * unit),
                onPage.inflate(40 * unit),
              ],
            ),
            PageArt(
              state: (time, gaze, approach),
              paint: (canvas, size) {
                canvas
                  ..save()
                  ..translate(lens.dx, lens.dy)
                  ..scale(scale * zoom)
                  ..translate(-_doorway.dx, -_doorway.dy)
                  ..save()
                  ..translate(-gaze * 30 * (1 - approach), 0);
                paintHouse(canvas, wave: math.sin(time * 1.7));
                canvas
                  ..restore()
                  ..translate(-gaze * 60, 0);
                paintGarden(canvas, sway: math.sin(time * 0.8));
                canvas.restore();
                final lit = ((approach - 0.72) / 0.28).clamp(0.0, 1.0);
                if (lit <= 0) return;
                canvas.drawRect(
                  Offset.zero & size,
                  Paint()..color = Tint.cream.withValues(alpha: lit),
                );
              },
            ),
            Positioned.fromRect(rect: moonBox, child: SlotBox(moonSky)),
            Positioned(
              left: upright ? 0 : 20 * unit,
              width: upright ? size.width : 870 * unit,
              top: titleTop,
              child: Opacity(
                opacity: (1 - approach * 3).clamp(0, 1),
                child: _Title(unit: titleUnit),
              ),
            ),
            Positioned.fromRect(
              rect: onPage.reachable,
              child: SlideButton(
                focusBorder: giltRing,
                label: "Go in through the lit door",
                onTap: show?.nextStage,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Title extends StatelessWidget {
  const _Title({required this.unit});

  final double unit;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: "The Moon Thief",
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text("The", style: Serif.said(128 * unit, color: Tint.brass)),
        Transform.translate(
          offset: Offset(0, -34 * unit),
          child: Text(
            "Moon",
            style: Serif.bold(232 * unit).copyWith(height: 0.9),
          ),
        ),
        Transform.translate(
          offset: Offset(0, -23 * unit),
          child: Text(
            "Thief",
            style: Serif.bold(232 * unit).copyWith(height: 0.9),
          ),
        ),
        SizedBox(
          width: 460 * unit,
          height: 60 * unit,
          child: PageArt(
            paint: (canvas, size) {
              final line = Paint()
                ..color = Tint.brass
                ..strokeWidth = math.max(1, 3 * unit);
              final middle = size.center(Offset.zero);
              canvas
                ..drawLine(
                  Offset(0, middle.dy),
                  Offset(middle.dx - 60 * unit, middle.dy),
                  line,
                )
                ..drawLine(
                  Offset(middle.dx + 60 * unit, middle.dy),
                  Offset(size.width, middle.dy),
                  line,
                )
                ..spark(middle, 43 * unit, Tint.brass);
            },
          ),
        ),
      ],
    ),
  );
}

final _drawn = Signal.constant(0.0, debugLabel: "curtain drawn");
final _shutter = Signal.constant(0.0, debugLabel: "shutter");
final _camera = Signal.constant(0.0, debugLabel: "camera shown");
final _asked = Signal.constant(0.0, debugLabel: "who took it");
final _starLit = Signal.constant(0.0, debugLabel: "star lit");
final _printed = Signal.constant(0.0, debugLabel: "printed");
final _blink = Signal.constant(0.0, debugLabel: "lens blink");
final _handed = Signal.constant(0.0, debugLabel: "print handed over");

/// Inside: the moon on its stand, a curtain, a shutter, and then a stand
/// with nothing on it. The stand and the camera can be looked at in any
/// order.
class FlashSlide extends Scene {
  const FlashSlide();

  @override
  String get id => "Flash";

  @override
  String get label => "A flash";

  @override
  List<Script> entrance(AnimationRef ref) => [
    moonString.set(1),
    moon.to(moonStand, ref.pace(1200.ms)),
  ];

  @override
  Widget build(BuildContext context) => const _FlashPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("moon", (ref) sync* {
      ref.say("There it was a moment ago.");
      yield moonString(0, ref.pace(500.ms));
    });
    yield ref.stage("gone", (ref) sync* {
      ref.say(
        "See the star on the stand? Oh, look. Someone had a camera ready.",
      );
      yield _drawn(1, ref.pace(520.ms), curve: Curves.easeInOutCubic);
      yield [moon.leave(duration: Duration.zero), _camera.set(1)].all();
      yield _shutter(1, ref.pace(170.ms), curve: Curves.easeIn);
      yield _shutter(0, ref.pace(340.ms), curve: Curves.easeOut);
      yield wait(ref.pace(200.ms));
      yield _drawn(0, ref.pace(760.ms), curve: Curves.easeInOutCubic);
      yield _asked(1, ref.pace(300.ms));
    });
    yield [
      _starLit(1, ref.pace(400.ms)),
      _printed(1, ref.pace(500.ms), curve: Curves.easeOutCubic),
    ].all();
    yield [
      photo.to(printCamera, Duration.zero),
      printTilt.set(6.degrees),
      photo.fadeIn(duration: Duration.zero),
      _handed.set(1),
    ].sequence();
  }
}

class _FlashPage extends StatelessWidget {
  const _FlashPage();

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final upright = size.upright;
      final standTop = upright
          ? Offset(size.width * 0.36, size.height * 0.62)
          : Offset(size.width * 0.44, size.height * 0.60);
      final standBox = Rect.fromLTWH(
        standTop.dx - 170 * unit,
        standTop.dy - 10 * unit,
        340 * unit,
        290 * unit,
      );
      final moonBox = Rect.fromCenter(
        center: standTop - Offset(-8 * unit, 112 * unit),
        width: 262 * unit,
        height: 243 * unit,
      );
      final lens = upright
          ? Offset(size.width * 0.73, size.height * 0.62)
          : Offset(size.width * 0.70, size.height * 0.57);
      final small = unit * 0.82;
      final cameraBox = Rect.fromLTRB(
        lens.dx - 160 * small,
        lens.dy - 150 * small,
        lens.dx + 160 * small,
        lens.dy + 430 * small,
      );
      final printWide = 250 * small;
      final printTall = printWide * photoDesign.height / photoDesign.width;
      final printBox = Rect.fromLTWH(
        lens.dx - printWide / 2,
        cameraBox.top + 30 * small - printTall,
        printWide,
        printTall,
      );
      final camera = ref.watch(_camera);
      final printed = ref.watch(_printed);
      final handed = ref.watch(_handed);
      final lit = ref.watch(_starLit);
      final blink = ref.watch(_blink);
      final question = Rect.fromLTWH(
        size.width * (upright ? 0.07 : 0.2),
        size.height * (upright ? 0.23 : 0.13),
        size.width * (upright ? 0.86 : 0.6),
        (upright ? 328 : 130) * unit,
      );
      final show = context.show;
      return Stack(
        fit: StackFit.expand,
        children: [
          Stars(
            quiet: [
              standBox.expandToInclude(moonBox).inflate(20 * unit),
              cameraBox.expandToInclude(printBox).reachable,
              question,
            ],
          ),
          Positioned.fromRect(
            rect: standBox,
            child: Cutout(
              design: standDesign,
              state: lit,
              paint: (canvas) => paintStand(canvas, lit: lit),
            ),
          ),
          Positioned.fromRect(
            rect: moonBox,
            child: SlotBox(moonStand, depth: SlotDepth.inPage),
          ),
          if (camera > 0 && handed < 1)
            Positioned.fromRect(
              rect: printBox,
              child: ClipRect(
                clipper: const _Above(),
                child: Transform.translate(
                  offset: Offset(0, printTall * 0.8 * (1 - printed)),
                  child: Transform.rotate(
                    angle: 6.degrees * printed,
                    child: const Cutout(design: photoDesign, paint: paintPhoto),
                  ),
                ),
              ),
            ),
          Positioned.fromRect(rect: printBox, child: SlotBox(printCamera)),
          if (camera > 0)
            Positioned.fromRect(
              rect: cameraBox,
              child: Cutout(
                design: cameraDesign,
                state: blink,
                paint: (canvas) => paintCamera(canvas, blink: blink),
              ),
            ),
          PageArt(
            state: ref.watch(_drawn),
            paint: (canvas, size) =>
                paintCurtain(canvas, size, drawn: ref.read(_drawn)),
          ),
          Positioned.fromRect(
            rect: question,
            child: Words(
              "Who took it?",
              lineWidth: upright ? size.width * 0.52 : null,
              style: Serif.bold((upright ? 145 : 98) * unit),
              shown: ref.watch(_asked),
            ),
          ),
          PageArt(
            state: ref.watch(_shutter),
            paint: (canvas, size) =>
                paintShutter(canvas, size, ref.read(_shutter)),
          ),
          Positioned.fromRect(
            rect: standBox.reachable,
            child: SlideButton(
              focusBorder: giltRing,
              label: "Look at the stand. A star is cut into it.",
              onTap: show == null
                  ? null
                  : () => show.scripts.play(
                      touched(
                        500.ms,
                        (time) => _starLit(1, time),
                      ).keyed("star"),
                    ),
            ),
          ),
          if (camera > 0)
            Positioned.fromRect(
              rect: cameraBox.expandToInclude(printBox).reachable,
              child: SlideButton(
                focusBorder: giltRing,
                label: "Look at the camera. A print sticks out of it.",
                onTap: show == null
                    ? null
                    : () => show.scripts.play(
                        touched(
                          560.ms,
                          (time) => [
                            _printed(1, time, curve: Curves.easeOutCubic),
                            [
                              _blink(1, time * 0.25),
                              _blink(0, time * 0.5),
                            ].sequence(),
                          ].all(),
                        ).keyed("camera"),
                      ),
              ),
            ),
        ],
      );
    },
  );
}

/// Cuts a box off at its own bottom edge and lets it show above itself.
class _Above extends CustomClipper<Rect> {
  const _Above();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, -size.height * 3, size.width * 2, size.height);

  @override
  bool shouldReclip(_Above old) => false;
}

/// The photograph, held up. A thumb covers its left half until it moves;
/// then the star and the ears can each be brought close.
class PhotographSlide extends Scene {
  const PhotographSlide();

  @override
  String get id => "Photograph";

  @override
  String get label => "The photograph";

  @override
  List<Script> entrance(AnimationRef ref) => [
    photo.to(printHeld, ref.pace(900.ms)),
    printTilt((-5).degrees, ref.pace(900.ms)),
    thumb(
      1,
      ref.pace(520.ms),
      curve: Curves.easeOutCubic,
    ).delayed(ref.pace(420.ms)),
  ];

  @override
  Widget build(BuildContext context) => const _PhotographPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("covered", (ref) sync* {
      ref.say("Same stand. There's the hand lifting our moon.");
    });
    yield ref.stage("uncovered", (ref) sync* {
      ref.say("Can you see what's on the thief's head?");
      yield thumb(0, ref.pace(560.ms), curve: Curves.easeInOutCubic);
    });
    yield closeUp(0, ref.pace(300.ms));
    final mask = hangings[photographed]!.plaque;
    yield shadow.set(1);
    yield mask.to(photographedMask, Duration.zero);
    yield mask.fadeIn(duration: Duration.zero);
  }
}

class _PhotographPage extends StatelessWidget {
  const _PhotographPage();

  static const _ears = Offset(-232, -70);

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final upright = size.upright;
      final wide = upright
          ? size.width * 0.94
          : math.min(size.width * 0.695, size.height * 1.18);
      final box = Rect.fromCenter(
        center: Offset(size.width / 2, size.height * (upright ? 0.45 : 0.47)),
        width: wide,
        height: wide * photoDesign.height / photoDesign.width,
      );
      final scale = wide / photoDesign.width;
      Rect around(Offset point, double reach) {
        final turned = Offset.fromDirection(
          (point - photoDesign.center).direction - 5.degrees,
          (point - photoDesign.center).distance,
        );
        return Rect.fromCircle(
          center: box.center + turned * scale,
          radius: reach * scale,
        ).reachable;
      }

      final covered = ref.watch(thumb) > 0.5;
      final close = ref.watch(closeUp) > 0;
      final show = context.show;
      void look(Offset at) => show?.scripts.play(
        touched(
          440.ms,
          (time) => [
            detail.set(at),
            closeUp(1, time, curve: Curves.easeInOutCubic),
          ].sequence(),
        ).keyed("detail"),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          const PageArt(paint: paintCurtain),
          Positioned.fromRect(rect: box, child: SlotBox(printHeld)),
          Positioned.fromRect(
            rect: around(photoHead, 240 * 1.03 / 1.25),
            child: SlotBox(photographedMask),
          ),
          Positioned.fromRect(
            rect: box,
            child: Semantics(image: true, label: photoLabel),
          ),
          if (covered)
            Positioned.fromRect(
              rect: box,
              child: SlideButton(
                focusBorder: giltRing,
                label: "Move the thumb off the photograph",
                onTap: show?.nextStage,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (event) {
                    final delta = event.delta;

                    if (ref.read(still)) return;
                    ref.set(
                      thumb,
                      (ref.read(thumb) - delta.distance / wide).clamp(
                        0.55,
                        1.0,
                      ),
                    );
                  },
                  onPanEnd: (_) => show?.nextStage(),
                ),
              ),
            ),
          if (!covered && !close) ...[
            Positioned.fromRect(
              rect: around(photoStar, 110),
              child: SlideButton(
                focusBorder: ovalRing,
                label: "Look closer at the star on the stand",
                onTap: show == null ? null : () => look(photoStar),
              ),
            ),
            Positioned.fromRect(
              rect: around(_ears, 190),
              child: SlideButton(
                focusBorder: ovalRing,
                label: "Look closer at what is on the thief's head",
                onTap: show == null ? null : () => look(_ears),
              ),
            ),
          ],
          if (close)
            Positioned.fill(
              child: SlideButton(
                focusBorder: giltRing,
                label: "Step back from the photograph",
                onTap: show == null
                    ? null
                    : () => show.scripts.play(
                        touched(
                          320.ms,
                          (time) => closeUp(0, time),
                        ).keyed("detail"),
                      ),
              ),
            ),
        ],
      );
    },
  );
}
