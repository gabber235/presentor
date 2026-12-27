import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:moon_thief/art.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/gallery.dart";
import "package:moon_thief/look.dart";
import "package:moon_thief/stage.dart";
import "package:presentor/presentor.dart";

/// Where the three frames, their names and what goes with them stand on a
/// page: side by side on a wide one, one above the other with the names
/// beside the faces on an upright one.
extension type _Lineup(Size size) {
  double get _unit => size.unit;

  Offset _middle(int index) => size.upright
      ? Offset(
          size.width * 0.262,
          size.height * const [0.323, 0.532, 0.741][index],
        )
      : Offset(
          size.width * const [390 / 1920, 0.5, 1530 / 1920][index],
          size.height * 0.503,
        );

  Rect frame(int index) {
    final tall = size.upright
        ? math.min(490 * _unit, size.height * 0.202)
        : 628 * _unit;
    return Rect.fromCenter(
      center: _middle(index),
      width: tall * portraitDesign.width / portraitDesign.height,
      height: tall,
    );
  }

  Rect name(int index) => size.upright
      ? Rect.fromCenter(
          center: Offset(size.width * 0.62, _middle(index).dy),
          width: size.width * 0.33,
          height: 154 * _unit,
        )
      : Rect.fromCenter(
          center: Offset(_middle(index).dx, size.height * 0.87),
          width: 420 * _unit,
          height: 110 * _unit,
        );

  Rect get headline => size.upright
      ? Rect.fromLTRB(
          size.width * 0.055,
          size.height * 0.044,
          size.width * 0.667,
          size.height * 0.21,
        )
      : Rect.fromLTWH(
          size.width * 0.2,
          size.height * 0.085,
          size.width * 0.6,
          150 * _unit,
        );

  Rect row(int index) => size.upright
      ? Rect.fromCenter(
          center: Offset(size.width / 2, _middle(index).dy),
          width: size.width * 0.88,
          height: size.height * 0.204,
        )
      : frame(index);

  Widget gallery(Gallery room) => room.wall(
    frames: [for (var i = 0; i < 3; i++) frame(i)],
    quiet: [
      Rect.fromLTRB(0, 0, size.width, headline.bottom),
      if (size.upright)
        Rect.fromLTRB(
          size.width * 0.43,
          headline.bottom,
          size.width * 0.79,
          size.height,
        )
      else
        Rect.fromLTRB(0, name(0).top, size.width, size.height),
      if (size.upright) Rect.fromLTRB(0, buttons.top, size.width, size.height),
    ],
  );

  Rect get buttons => Rect.fromCenter(
    center: Offset(size.width / 2, size.height * (size.upright ? 0.908 : 0.87)),
    width: size.width * (size.upright ? 0.9 : 0.6),
    height: math.max(52, (size.upright ? 168 : 130) * _unit),
  );

  /// Where a mask hovers before it is tried on the guest at [index].
  Rect over(int index) => size.upright
      ? Rect.fromCenter(
          center: Offset(size.width * 0.88, _middle(index).dy),
          width: 230 * _unit,
          height: 230 * _unit,
        )
      : Rect.fromCenter(
          center: Offset(_middle(index).dx, frame(index).top - 10 * _unit),
          width: 300 * _unit,
          height: 300 * _unit,
        );

  /// The empty corner under the frame at [index], on its [side].
  Rect corner(int index, {required double side}) {
    final box = frame(index);
    final reach = box.width * 0.36;
    return Rect.fromCenter(
      center: Offset(
        box.center.dx + side * box.width * 0.4,
        box.bottom - reach * 0.36,
      ),
      width: reach,
      height: reach * 0.6,
    );
  }

  /// Where someone who is not in a frame stands.
  Rect get aside => size.upright
      ? over(0)
      : Rect.fromCenter(
          center: Offset(size.width * 0.085, size.height * 0.2),
          width: 230 * _unit,
          height: 230 * _unit,
        );
}

final _picked = Signal<Guest?>.constant(null, debugLabel: "picked");
final _turnedOver = Signal.constant(false, debugLabel: "picked turned over");
final _headline = Signal.constant(1.0, debugLabel: "headline");
final _nudge = Signal.constant(0.0, debugLabel: "nudge");

Script _pick(Guest guest) => act((tx) {
  final time = tx.read(still) ? Duration.zero : 420.ms;
  final sitter = sitters[guest]!;
  if (tx.read(_picked) != guest) {
    return [
      _headline(0, time * 0.3),
      [_picked.set(guest), _turnedOver.set(true)].all(),
      [
        for (final other in sitters.values)
          if (other != sitter) ...[
            other.turned(0, time),
            other.frame.presence(0.35, time),
          ],
        sitter.frame.presence(1, time),
        sitter.turned(1, time, curve: Curves.easeInOutCubic),
        _headline(1, time * 0.6),
      ].all(),
    ].sequence();
  }
  final over = !tx.read(_turnedOver);
  return [
    _headline(0, time * 0.3),
    _turnedOver.set(over),
    [
      sitter.turned(over ? 1 : 0, time, curve: Curves.easeInOutCubic),
      _headline(1, time * 0.6),
    ].all(),
  ].sequence();
}).keyed("accuse");

Script _release() => touched(
  420.ms,
  (time) => [
    _headline(0, time * 0.3),
    [_picked.set(null), _turnedOver.set(false)].all(),
    [
      for (final sitter in sitters.values) sitter.rest(time),
      _headline(1, time * 0.6),
    ].all(),
  ].sequence(),
).keyed("accuse");

/// The three suspects. A touch turns a frame over to what that guest
/// said; another turns it back and asks whether to accuse them. Only a
/// yes accuses anyone.
class AccusationSlide extends Scene {
  const AccusationSlide();

  @override
  String get id => "Accusation";

  @override
  String get label => "The accusation";

  @override
  List<Script> entrance(AnimationRef ref) => [
    for (final sitter in sitters.values)
      if (sitter.guest == Guest.values.last)
        sitter.frame.to(sitter.row, ref.pace(700.ms))
      else
        sitter.frame.slideIn(
          sitter.row,
          ref.pace(600.ms),
          offset: const Offset(-90, 0),
          curve: Curves.easeOutCubic,
        ),
    [
      for (final sitter in sitters.values)
        sitter.turned(0, ref.pace(420.ms), curve: Curves.easeInOutCubic),
    ].stagger(ref.pace(120.ms)).delayed(ref.pace(650.ms)),
  ];

  @override
  Widget build(BuildContext context) => const _AccusationPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("suspects", (ref) sync* {
      ref.say(
        "Who was wearing those ears? You can turn the portraits over if "
        "you'd like another look at what they said.",
      );
    });
    yield ref.stage("decide", (ref) sync* {
      yield [
        for (final sitter in sitters.values)
          [
            sitter.bow(4.degrees, ref.pace(160.ms)),
            sitter.bow(0, ref.pace(240.ms)),
          ].sequence(),
      ].stagger(ref.pace(110.ms));
      yield _nudge.set(1);
    });
    yield [
      _nudge.set(0),
      _picked.set(null),
      _turnedOver.set(false),
      _headline.set(1),
      for (final sitter in sitters.values) sitter.rest(ref.pace(300.ms)),
    ].all();
  }
}

class _AccusationPage extends StatefulWidget {
  const _AccusationPage();

  @override
  State<_AccusationPage> createState() => _AccusationPageState();
}

class _AccusationPageState extends State<_AccusationPage> {
  final _first = FocusNode(debugLabel: "first suspect");
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final show = context.show;
    if (show == null || show.signals.read(guess) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || show.currentSlide is! AccusationSlide) return;
      show.scripts.play(
        act((tx) {
          tx.set(guess, null);
          return nothing;
        }),
      );
    });
  }

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final places = _Lineup(size);
      final picked = ref.watch(_picked);
      final over = ref.watch(_turnedOver);
      final confirming = picked != null && !over;
      final nudged = ref.watch(_nudge) > 0;
      final show = context.show;
      if (nudged && !_requested) {
        _requested = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _first.requestFocus();
        });
      }
      final text = picked == null
          ? "Who took the moon?"
          : over
          ? "\u201C${Statement.of(picked).answer}\u201D"
          : "Accuse ${picked.title}?";
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (event) {
          if (event.primaryVelocity != null && event.primaryVelocity! > 0) {
            show?.previousStage();
            return;
          }
          _first.requestFocus();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            places.gallery(Gallery.lineup),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _first.requestFocus,
            ),
            Positioned.fromRect(
              rect: places.headline,
              child: Words(
                text,
                lineWidth: size.upright ? places.headline.width : null,
                style: picked != null && over
                    ? Serif.said((size.upright ? 115 : 96) * unit)
                    : Serif.bold((size.upright ? 124 : 98) * unit),
                shown: ref.watch(_headline),
              ),
            ),
            for (final (index, sitter) in sitters.values.indexed) ...[
              Positioned.fromRect(
                rect: places.frame(index),
                child: SlotBox(sitter.row, depth: SlotDepth.inPage),
              ),
              if (size.upright || !confirming)
                Positioned.fromRect(
                  rect: places.name(index).reachable,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: show == null
                        ? null
                        : () => show.scripts.play(_pick(sitter.guest)),
                    child: Words(
                      sitter.guest.title,
                      style: Serif.bold(
                        (size.upright ? 118 : 83) * unit,
                        color: Tint.brass,
                      ),
                      shown: picked == null || picked == sitter.guest
                          ? 1
                          : 0.35,
                    ),
                  ),
                ),
              Positioned.fromRect(
                rect: places.row(index).reachable,
                child: SlideButton(
                  focusBorder: size.upright ? giltRing : ovalRing,
                  label: picked != sitter.guest
                      ? "${sitter.guest.title}. Turn the portrait over"
                      : over
                      ? "${sitter.guest.title} said: "
                            "${Statement.of(sitter.guest).answer} Turn the "
                            "portrait back"
                      : "${sitter.guest.title}. Turn the portrait over again",
                  focusNode: index == 0 ? _first : null,
                  onTap: show == null
                      ? null
                      : () => show.scripts.play(_pick(sitter.guest)),
                ),
              ),
            ],
            if (confirming)
              Positioned.fromRect(
                rect: places.buttons,
                child: Opacity(
                  opacity: ref.watch(_headline).clamp(0, 1),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Answer(
                        "Yes",
                        label: "Yes, accuse ${picked.title}",
                        color: Tint.brass,
                        unit: unit,
                        onTap: show == null
                            ? null
                            : () {
                                show.scripts.play(
                                  act((tx) {
                                    tx.set(guess, picked);
                                    return nothing;
                                  }),
                                );
                                show.nextSlide();
                              },
                      ),
                      SizedBox(width: (size.upright ? 45 : 90) * unit),
                      _Answer(
                        "Go back",
                        label: "Go back to the three portraits",
                        color: Tint.cream,
                        unit: unit,
                        onTap: show == null
                            ? null
                            : () => show.scripts.play(_release()),
                      ),
                    ],
                  ),
                ),
              ),
            PhotoDesk(corner: size.photoCorner, open: size.photoOpen),
          ],
        ),
      );
    },
  );
}

class _Answer extends StatelessWidget {
  const _Answer(
    this.text, {
    required this.label,
    required this.color,
    required this.unit,
    required this.onTap,
  });

  final String text;
  final String label;
  final Color color;
  final double unit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SlideButton(
    focusBorder: giltRing,
    label: label,
    onTap: onTap,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 36 * unit, vertical: 8 * unit),
      child: Text(
        text,
        style: Serif.bold(
          (MediaQuery.sizeOf(context).upright ? 112 : 83) * unit,
          color: color,
        ),
      ),
    ),
  );
}

final _said = Signal.constant(0.0, debugLabel: "verdict said");
final _figure = Signal.constant(0.0, debugLabel: "someone else");
final _shoes = Signal.constant(0.0, debugLabel: "shoes brought in");
final _marks = {
  for (final guest in [Guest.nell, Guest.otto])
    guest: Signal.constant(0.0, debugLabel: "${guest.name} shoe mark"),
};
final _over = {
  for (final guest in Guest.values) guest: Slot("mask over ${guest.name}"),
};
final _on = {
  for (final guest in Guest.values) guest: Slot("mask on ${guest.name}"),
};

/// What the talk says to the accusation, and then the proof: the fox is
/// tried on each guest, and the hare and the owl fall into place.
class VerdictSlide extends Scene {
  const VerdictSlide();

  @override
  String get id => "Verdict";

  @override
  String get label => "Try the masks";

  @override
  ReviewAdvance get reviewAdvance => ReviewAdvance.replay;

  @override
  List<Script> entrance(AnimationRef ref) => [
    for (final sitter in sitters.values)
      sitter.frame.to(sitter.proof, ref.pace(500.ms)),
  ];

  @override
  Widget build(BuildContext context) => const _VerdictPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    final nell = sitters[Guest.nell]!;
    final otto = sitters[Guest.otto]!;
    final fox = hangings[Mask.fox]!;
    final owl = hangings[Mask.owl]!;
    final hare = hangings[Mask.hare]!;
    Script wear(Hanging hanging, Guest guest) => [
      hanging.worn.set(1),
      hanging.plaque.slideIn(
        _on[guest]!,
        ref.pace(560.ms),
        offset: const Offset(0, -80),
        curve: Curves.easeOutCubic,
      ),
    ].sequence();

    yield ref.stage("answer", (ref) sync* {
      final accused = ref.read(guess);
      if (accused == null) return;
      final verdict = Verdict.of(accused);
      ref.say(switch (verdict) {
        Verdict.nell =>
          "Nell had someone to bow to. That rules her out. Let's find the "
              "fox.",
        Verdict.pip =>
          "Nell danced with the fox. Otto had the fox for a partner too. "
              "That leaves Pip inside the fox mask.",
        Verdict.otto =>
          "Otto! You spotted the only person who could have worn those "
              "ears.",
      });
      yield _said(1, ref.pace(300.ms));
      switch (verdict) {
        case Verdict.nell:
          yield _figure(1, ref.pace(420.ms), curve: Curves.easeOutBack);
          yield nell.bow((-11).degrees, ref.pace(380.ms));
        case Verdict.pip:
          yield [wear(fox, Guest.pip), _shoes(1, ref.pace(620.ms))].all();
        case Verdict.otto:
          yield [
            otto.ears(1, ref.pace(620.ms), curve: Curves.easeOutBack),
            otto.gaze(const Offset(0, -0.6), ref.pace(300.ms)),
          ].all();
      }
    });
    yield ref.stage("proof", (ref) sync* {
      ref.say(
        "Only Pip could be the fox. Nell bowed to the hare, so the hare "
        "must be Otto. And Nell was our owl.",
      );
      yield [
        _said(0, ref.pace(200.ms)),
        _figure(0, ref.pace(200.ms)),
        _shoes(0, ref.pace(200.ms)),
        for (final sitter in sitters.values)
          sitter.frame.presence(1, ref.pace(300.ms)),
        nell.bow(0, ref.pace(200.ms)),
        otto.ears(0, ref.pace(200.ms)),
        otto.gaze(Offset.zero, ref.pace(200.ms)),
        if (ref.read(guess) == Guest.pip)
          fox.plaque.leave(duration: ref.pace(200.ms)),
      ].all();
      yield fox.worn.set(1);
      yield fox.plaque.slideIn(
        _over[Guest.nell]!,
        ref.pace(420.ms),
        offset: const Offset(0, -50),
      );
      yield _marks[Guest.nell]!(1, ref.pace(320.ms), curve: Curves.easeOutBack);
      yield fox.plaque.to(_over[Guest.otto]!, ref.pace(480.ms));
      yield _marks[Guest.otto]!(1, ref.pace(320.ms), curve: Curves.easeOutBack);
      yield fox.plaque.to(_over[Guest.pip]!, ref.pace(480.ms));
      yield fox.plaque.to(_on[Guest.pip]!, ref.pace(520.ms));
      yield nell.bow(9.degrees, ref.pace(300.ms));
      yield wear(hare, Guest.otto);
      yield nell.bow(0, ref.pace(300.ms));
      yield wear(owl, Guest.nell);
      yield [for (final mark in _marks.values) mark(0, ref.pace(300.ms))].all();
    });
    yield otto.gaze(const Offset(1, -0.4), ref.pace(320.ms));
  }
}

class _VerdictPage extends StatelessWidget {
  const _VerdictPage();

  static const _shoeBox = Rect.fromLTRB(-150, -70, 150, 70);

  static void _pair(Canvas canvas) => canvas
    ..placed(
      const Offset(-66, 10),
      turn: -14.degrees,
      () => paintShoe(canvas, Tint.cream),
    )
    ..placed(
      const Offset(70, -8),
      turn: 10.degrees,
      () => paintShoe(canvas, Tint.cream),
    );

  static void _scuffed(Canvas canvas) => canvas.placed(
    Offset.zero,
    scale: 1.5,
    () => paintShoe(canvas, Tint.cream, paw: Tint.lacquer),
  );

  static void _someone(Canvas canvas) {
    canvas
      ..disc(Offset.zero, 226, Tint.slate)
      ..save()
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 226)),
      )
      ..card("M-230 240Q-210 120 -70 96L70 96Q210 120 230 240Z", Tint.deep)
      ..disc(const Offset(0, 10), 112, Tint.deep, tall: 128)
      ..restore()
      ..placed(const Offset(0, 6), () => paintMask(canvas, Mask.hare));
  }

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final places = _Lineup(size);
      final accused = ref.watch(guess);
      final verdict = accused == null ? null : Verdict.of(accused);
      final someone = ref.watch(_figure);
      final shoes = ref.watch(_shoes);
      final show = context.show;
      final solved = ref.watch(hangings[Mask.owl]!.plaque.presence) >= 1;
      Widget mark(Rect at, double shown, void Function(Canvas) paint) =>
          Positioned.fromRect(
            rect: at,
            child: Opacity(
              opacity: shown.clamp(0, 1),
              child: Transform.scale(
                scale: 0.6 + 0.4 * shown,
                child: Cutout(design: _shoeBox, paint: paint),
              ),
            ),
          );
      final slide = (1 - shoes) * 260 * unit;
      return Stack(
        fit: StackFit.expand,
        children: [
          places.gallery(Gallery.proof),
          if (verdict != null)
            Positioned.fromRect(
              rect: places.headline,
              child: Words(
                verdict.caught ? "\u201C${verdict.words}\u201D" : verdict.words,
                lineWidth: size.upright ? places.headline.width : null,
                style: verdict.caught
                    ? Serif.said((size.upright ? 116 : 100) * unit)
                    : Serif.bold((size.upright ? 123 : 96) * unit),
                shown: ref.watch(_said),
              ),
            ),
          for (final (index, sitter) in sitters.values.indexed) ...[
            Positioned.fromRect(
              rect: places.frame(index),
              child: SlotBox(sitter.proof, depth: SlotDepth.inPage),
            ),
            Positioned.fromRect(
              rect: places.frame(index),
              child: SlotBox(_on[sitter.guest]!, depth: SlotDepth.inPage),
            ),
            Positioned.fromRect(
              rect: places.over(index),
              child: SlotBox(_over[sitter.guest]!, depth: SlotDepth.inPage),
            ),
            Positioned.fromRect(
              rect: places.name(index),
              child: Words(
                sitter.guest.title,
                style: Serif.bold(
                  (size.upright ? 118 : 83) * unit,
                  color: Tint.brass,
                ),
              ),
            ),
          ],
          if (someone > 0)
            Positioned.fromRect(
              rect: places.aside,
              child: Opacity(
                opacity: someone.clamp(0, 1),
                child: Transform.scale(
                  scale: 0.7 + 0.3 * someone,
                  child: const Cutout(design: plaqueDesign, paint: _someone),
                ),
              ),
            ),
          if (shoes > 0) ...[
            mark(
              places.corner(2, side: -1).shift(Offset(-slide, 0)),
              shoes,
              _pair,
            ),
            mark(
              places.corner(2, side: 1).shift(Offset(slide, 0)),
              shoes,
              _scuffed,
            ),
          ],
          mark(
            places.corner(0, side: 1),
            ref.watch(_marks[Guest.nell]!),
            _pair,
          ),
          mark(
            places.corner(1, side: 1),
            ref.watch(_marks[Guest.otto]!),
            _scuffed,
          ),
          if (solved)
            Positioned.fromRect(
              rect: places.frame(1).reachable,
              child: SlideButton(
                focusBorder: ovalRing,
                label: "Hold the photograph against the hare",
                onTap: show == null
                    ? null
                    : () => show.scripts.play(openPhoto(Mask.hare)),
              ),
            ),
          PhotoDesk(corner: size.photoCorner, open: size.photoOpen),
        ],
      );
    },
  );
}

final _open = Signal.constant(0.0, debugLabel: "curtain open");
final _pull = Signal.constant(0.0, debugLabel: "cord pulled");
final _rock = Signal.constant(0.0, debugLabel: "boat rocked");
final _star = Signal.constant(0.0, debugLabel: "star to the sail");
final _hand = Signal.constant(0.0, debugLabel: "hand");

/// The hiding place: a pull on the cord opens the curtain on a boat in a
/// paper sea, with the moon hung over it.
class TideSlide extends Scene {
  const TideSlide();

  @override
  String get id => "Tide";

  @override
  String get label => "The hiding place";

  @override
  List<Script> entrance(AnimationRef ref) => [
    for (final sitter in sitters.values)
      sitter.frame.leave(duration: ref.pace(400.ms)),
    for (final hanging in hangings.values)
      hanging.plaque.leave(duration: ref.pace(400.ms)),
    photo.leave(duration: ref.pace(400.ms)),
  ];

  @override
  Widget build(BuildContext context) => const _TidePage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("cord", (ref) sync* {
      ref.say("Otto, where did you put it?");
    });
    yield ref.stage("sea", (ref) sync* {
      ref.say("Well, you can't sail home in the dark.");
      yield _pull(1, ref.pace(200.ms), curve: Curves.easeOut);
      yield [
        _pull(0, ref.pace(700.ms), curve: Curves.elasticOut),
        _open(1, ref.pace(1100.ms), curve: Curves.easeInOutCubic),
        _star(
          1,
          ref.pace(1200.ms),
          curve: Curves.easeInOutCubic,
        ).delayed(ref.pace(300.ms)),
        [
          moonString.set(0),
          [
            moon.slideIn(
              moonSea,
              ref.pace(900.ms),
              offset: const Offset(260, 0),
              curve: Curves.easeOutCubic,
            ),
            _hand(1, ref.pace(900.ms), curve: Curves.easeOutCubic),
          ].all(),
          _hand(0, ref.pace(600.ms), curve: Curves.easeInCubic),
        ].sequence().delayed(ref.pace(800.ms)),
      ].all();
    });
  }
}

class _TidePage extends StatelessWidget {
  const _TidePage();

  static const _hand_ =
      "M100 121L113 69Q110 23 122 39L133 68L170 6Q178 -4 185 4L160 56L203 "
      "23Q217 13 219 27L186 61L219 51Q237 49 226 66L163 117L129 139Z";

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final upright = size.upright;
      final calm = ref.watch(still);
      final time = calm ? 0.0 : ref.watch(night);
      final open = ref.watch(_open);
      final pull = ref.watch(_pull);
      final rock = ref.watch(_rock);
      final star = ref.watch(_star);
      final hand = ref.watch(_hand);
      final small = unit * (upright ? 0.8 : 1.04);
      final keel = Offset(
        size.width * (upright ? 0.45 : 0.49),
        size.height - (upright ? 300 : 329) * unit,
      );
      final pitch = (-6 + 3 * math.sin(time * 1.1) + 16 * rock).degrees;
      final bob = Offset(0, 8 * unit * math.sin(time * 1.3));
      final moonBox = upright
          ? Rect.fromCenter(
              center: Offset(size.width * 0.65, size.height * 0.41),
              width: 370 * unit,
              height: 344 * unit,
            )
          : Rect.fromCenter(
              center: Offset(size.width * 0.66, size.height * 0.325),
              width: 414 * unit,
              height: 385 * unit,
            );
      final standTop = upright
          ? Offset(size.width * 0.36, size.height * 0.62)
          : Offset(size.width * 0.44, size.height * 0.60);
      final sunk = standTop + Offset(0, open * 620 * unit);
      final cord = Offset(size.width * (upright ? 0.80 : 0.765), 0);
      final length = size.height * (0.36 - 0.55 * open) / unit + 70 * pull;
      final tassel = Rect.fromCenter(
        center: cord + Offset(0, (length + 60) * unit),
        width: 110 * unit,
        height: 200 * unit,
      );
      final sail = Offset.fromDirection(
        boatStar.direction + pitch,
        boatStar.distance * small,
      );
      final flight = Offset.lerp(
        standTop + standStar * unit,
        keel + bob + sail,
        star,
      )!;
      final boat = Rect.fromCenter(
        center: keel - Offset(0, 140 * small),
        width: 590 * small,
        height: 400 * small,
      ).reachable;
      final side = math.max(52.0, 110 * unit);
      final restart = Rect.fromLTWH(
        70 * unit,
        size.height - 70 * unit - side,
        side,
        side,
      );
      final show = context.show;
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => show?.scripts.play(nothing.keyed("rock")),
        onPointerMove: open < 1 || calm
            ? null
            : (event) => ref.set(
                _rock,
                (ref.read(_rock) + event.delta.dx / (260 * unit)).clamp(
                  -1.0,
                  1.0,
                ),
              ),
        onPointerUp: (_) => show?.scripts.play(
          touched(
            1400.ms,
            (time) => _rock(0, time, curve: Curves.elasticOut),
          ).keyed("rock"),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Stars(quiet: [boat, moonBox.inflate(20 * unit), restart, tassel]),
            PageArt(
              state: (time, rock, star >= 1),
              paint: (canvas, size) {
                void row(double up, Color color, Color crest, double drift) {
                  canvas
                    ..save()
                    ..translate(0, size.height - up * unit)
                    ..scale(unit);
                  paintWaves(
                    canvas,
                    size.width / unit,
                    color: color,
                    crest: crest,
                    drift: drift,
                  );
                  canvas.restore();
                }

                row(255, Tint.sea, Tint.foam, time * 18);
                canvas.placed(
                  keel + bob,
                  turn: pitch,
                  scale: small,
                  () => paintBoat(canvas, star: star >= 1 ? 1 : 0),
                );
                row(179, Tint.foam, Tint.sea, -time * 26);
                row(103, Tint.sea, Tint.foam, time * 34);
                row(27, Tint.ink, Tint.sea, -time * 44);
              },
            ),
            Positioned.fromRect(
              rect: moonBox,
              child: SlotBox(moonSea, depth: SlotDepth.inPage),
            ),
            if (hand > 0)
              PageArt(
                state: hand,
                paint: (canvas, size) => canvas.placed(
                  moonBox.centerRight +
                      Offset((40 + 620 * (1 - hand)) * unit, 10 * unit),
                  scale: 1.5 * unit,
                  flipped: true,
                  () => canvas
                    ..translate(-165, -72)
                    ..card(_hand_, const Color(0xFFAF6047))
                    ..card("M100 121L163 117L129 139L80 190L40 150Z", Tint.sea),
                ),
              ),
            PageArt(
              state: (open, pull, star > 0),
              paint: (canvas, size) {
                paintCurtain(canvas, size, drawn: 1 - open);
                if (open < 1) {
                  canvas.placed(
                    sunk,
                    scale: unit,
                    () => paintStand(canvas, lit: 1, star: star <= 0),
                  );
                }
                canvas.placed(
                  cord,
                  scale: unit,
                  () => paintCord(canvas, length),
                );
              },
            ),
            if (star > 0 && star < 1)
              PageArt(
                state: star,
                paint: (canvas, size) => canvas.spark(
                  flight - Offset(0, math.sin(star * math.pi) * 220 * unit),
                  (66 - 18 * star) * unit,
                  Color.lerp(Tint.brass, Tint.cream, star)!,
                  turn: star * math.pi,
                ),
              ),
            Positioned(
              left: size.width * (upright ? 0.19 : 0.14),
              right: size.width * (upright ? 0.24 : 0.14),
              top: size.height * (upright ? 0.24 : 0.2),
              height: (upright ? 325 : 150) * unit,
              child: Words(
                "Pull the cord.",
                lineWidth: upright ? size.width * 0.55 : null,
                style: Serif.bold((upright ? 141 : 98) * unit),
                shown: 1 - open * 3,
              ),
            ),
            if (open <= 0)
              Positioned.fromRect(
                rect: tassel.reachable,
                child: SlideButton(
                  focusBorder: giltRing,
                  label: "Pull the cord",
                  onTap: show?.nextStage,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (event) {
                      final delta = event.delta;

                      if (calm) return;
                      ref.set(
                        _pull,
                        (ref.read(_pull) + delta.dy / (100 * unit)).clamp(
                          0.0,
                          1.0,
                        ),
                      );
                    },
                    onPanEnd: (_) => show?.nextStage(),
                  ),
                ),
              ),
            if (open >= 1)
              Positioned.fromRect(
                rect: boat,
                child: SlideButton(
                  focusBorder: giltRing,
                  label: "Rock the boat",
                  onTap: show == null
                      ? null
                      : () => show.scripts.play(
                          touched(
                            300.ms,
                            (time) => [
                              _rock(0.7, time),
                              _rock(0, time * 4, curve: Curves.elasticOut),
                            ].sequence(),
                          ).keyed("rock"),
                        ),
                ),
              ),
            if (open >= 1)
              Positioned.fromRect(
                rect: restart,
                child: SlideButton(
                  focusBorder: ovalRing,
                  label: "Start a fresh game",
                  onTap: show == null
                      ? null
                      : () {
                          show.scripts.play(
                            act((tx) {
                              tx.set(guess, null);
                              return nothing;
                            }),
                          );
                          show.jumpTo(PresentationPosition.start);
                        },
                  child: Cutout(
                    design: const Rect.fromLTRB(-72, -72, 72, 72),
                    paint: (canvas) {
                      canvas
                        ..disc(Offset.zero, 69, Tint.ink)
                        ..ring(Offset.zero, 65, Tint.brass, 4);
                      paintReturn(canvas, Tint.cream);
                    },
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
