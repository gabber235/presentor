import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:moon_thief/art.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/look.dart";
import "package:moon_thief/stage.dart";
import "package:presentor/presentor.dart";

const _rules = ["One mask each.", "No swaps.", "Everyone tells the truth."];

final _rule = Signal.constant(0, debugLabel: "rule");
final _ruleShown = Signal.constant(0.0, debugLabel: "rule shown");
final _raised = Signal.constant(0.0, debugLabel: "masks raised");

/// The three rules, one line at a time: the masks rise on their hooks,
/// their ribbons tie, and the guests below them smile. Any mask can be
/// held against the photograph.
class RulesSlide extends Scene {
  const RulesSlide();

  @override
  String get id => "Rules";

  @override
  String get label => "The house rules";

  @override
  List<Script> entrance(AnimationRef ref) => [
    photo.to(printCorner, ref.pace(800.ms)),
    printTilt(4.degrees, ref.pace(800.ms)),
    hangings[photographed]!.plaque.to(
      hangings[photographed]!.hook,
      ref.pace(900.ms),
    ),
    shadow(0, ref.pace(680.ms)).delayed(ref.pace(180.ms)),
  ];

  @override
  Widget build(BuildContext context) => const _RulesPage();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one each", (ref) sync* {
      ref.say("One fox, one owl, one hare.");
      yield [
        [
          for (final hanging in hangings.values.where(
            (h) => h.mask != photographed,
          ))
            hanging.plaque.slideIn(
              hanging.hook,
              ref.pace(520.ms),
              offset: const Offset(0, 70),
              curve: Curves.easeOutBack,
            ),
        ].stagger(ref.pace(130.ms)),
        _ruleShown(1, ref.pace(320.ms)),
      ].all();
    });
    yield ref.stage("no swaps", (ref) sync* {
      ref.say("Each friend kept the same mask on all evening.");
      yield _ruleShown(0, ref.pace(140.ms));
      yield _rule.set(1);
      yield [
        _ruleShown(1, ref.pace(260.ms)),
        [
          for (final hanging in hangings.values)
            hanging.tied(1, ref.pace(520.ms), curve: Curves.easeOutCubic),
        ].stagger(ref.pace(130.ms)),
      ].all();
    });
    yield ref.stage("truth", (ref) sync* {
      ref.say(
        "And here's my favourite rule. Even the thief has to tell the truth.",
      );
      yield _ruleShown(0, ref.pace(140.ms));
      yield _rule.set(2);
      yield [
        _ruleShown(1, ref.pace(260.ms)),
        _raised(1, ref.pace(600.ms)),
        for (final hanging in hangings.values)
          hanging.plaque.to(hanging.shelf, ref.pace(600.ms)),
      ].all();
      yield [
        for (final sitter in sitters.values)
          sitter.frame.slideIn(
            sitter.wall,
            ref.pace(480.ms),
            offset: const Offset(0, 50),
            curve: Curves.easeOutCubic,
          ),
      ].stagger(ref.pace(110.ms));
      yield [
        for (final sitter in sitters.values) sitter.smile(1, ref.pace(360.ms)),
      ].stagger(ref.pace(110.ms));
    });
  }
}

class _RulesPage extends StatelessWidget {
  const _RulesPage();

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final upright = size.upright;
      final columns = upright
          ? const [0.19, 0.5, 0.81]
          : const [383 / 1920, 0.5, 1537 / 1920];
      Rect box(int column, double down, double wide, double tall) =>
          Rect.fromCenter(
            center: Offset(size.width * columns[column], size.height * down),
            width: wide * unit,
            height: tall * unit,
          );
      final hook = upright ? 300.0 : 452.0;
      final shelf = upright ? 250.0 : 300.0;
      final raised = ref.watch(_raised);
      final show = context.show;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: size.width * (upright ? 0.09 : 0.19),
            right: size.width * (upright ? 0.09 : 0.19),
            top: size.height * (upright ? 0.185 : 0.08),
            height: 150 * unit,
            child: Words(
              _rules[ref.watch(_rule)],
              style: Serif.bold((ref.watch(_rule) == 2 ? 89 : 98) * unit),
              shown: ref.watch(_ruleShown),
            ),
          ),
          for (final (index, hanging) in hangings.values.indexed) ...[
            Positioned.fromRect(
              rect: box(index, upright ? 0.46 : 0.575, hook, hook),
              child: SlotBox(hanging.hook, depth: SlotDepth.inPage),
            ),
            Positioned.fromRect(
              rect: box(index, upright ? 0.38 : 0.435, shelf, shelf),
              child: SlotBox(hanging.shelf, depth: SlotDepth.inPage),
            ),
          ],
          for (final (index, sitter) in sitters.values.indexed)
            Positioned.fromRect(
              rect: box(index, upright ? 0.63 : 0.745, 250, 319),
              child: SlotBox(sitter.wall, depth: SlotDepth.inPage),
            ),
          for (final (index, hanging) in hangings.values.indexed)
            Positioned.fromRect(
              rect: Rect.lerp(
                box(index, upright ? 0.46 : 0.575, hook, hook),
                box(index, upright ? 0.38 : 0.435, shelf, shelf),
                raised,
              )!.reachable,
              child: Touch(
                label:
                    "Hold the ${hanging.mask.name} mask against the "
                    "photograph",
                round: true,
                onTap: show == null
                    ? null
                    : () => show.scripts.play(openPhoto(hanging.mask)),
              ),
            ),
          PhotoDesk(corner: size.photoCorner, open: size.photoOpen),
        ],
      );
    },
  );
}

final _answered = {
  for (final guest in Guest.values)
    guest: Signal.constant(0.0, debugLabel: "${guest.name} answered"),
};
final _shoe = Signal.constant(0.0, debugLabel: "shoe lifted");

/// One guest, asked one question. A touch on the frame or the question
/// asks it; the reply then holds still.
class InterviewSlide extends Scene {
  const InterviewSlide(this.guest);

  /// Who is asked.
  final Guest guest;

  @override
  String get id => guest.title;

  @override
  String get label => guest.title;

  @override
  List<Script> entrance(AnimationRef ref) {
    final sitter = sitters[guest]!;
    if (guest == Guest.values.first) {
      return [
        _ruleShown(0, ref.pace(200.ms)),
        sitter.frame.to(witness, ref.pace(800.ms)),
        for (final other in sitters.values)
          if (other != sitter) other.frame.leave(duration: ref.pace(300.ms)),
        for (final hanging in hangings.values)
          hanging.plaque.leave(duration: ref.pace(300.ms)),
      ];
    }
    final before = sitters[Guest.values[guest.index - 1]]!;
    return [
      before.frame.slideOut(ref.pace(420.ms), offset: const Offset(-90, 0)),
      sitter.frame
          .slideIn(
            witness,
            ref.pace(520.ms),
            offset: const Offset(110, 0),
            curve: Curves.easeOutCubic,
          )
          .delayed(ref.pace(180.ms)),
    ];
  }

  @override
  Widget build(BuildContext context) => _InterviewPage(guest);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    final sitter = sitters[guest]!;
    final statement = Statement.of(guest);
    yield ref.stage("question", (ref) sync* {
      ref.say(switch (guest) {
        Guest.nell => "Nell, who did you dance with?",
        Guest.otto => "Otto, why the limp?",
        Guest.pip => "Pip, did you see anyone with the hare?",
      });
      if (guest != Guest.otto) return;
      yield _shoe(1, ref.pace(420.ms), curve: Curves.easeOutBack);
    });
    yield ref.stage("answer", (ref) sync* {
      ref.say(switch (guest) {
        Guest.nell => statement.answer,
        Guest.otto => "${statement.answer} Stepped right on my best shoe.",
        Guest.pip => statement.answer,
      });
      switch (guest) {
        case Guest.nell:
          yield [
            sitter.flower(1, ref.pace(700.ms), curve: Curves.easeInOutCubic),
            sitter.gaze(const Offset(0, -1), ref.pace(300.ms)),
          ].all();
        case Guest.otto:
          yield sitter.askew(0, ref.pace(420.ms), curve: Curves.easeOutBack);
        case Guest.pip:
          yield sitter.bow(13.degrees, ref.pace(260.ms));
          yield sitter.bow(0, ref.pace(300.ms));
      }
      yield _answered[guest]!(1, ref.pace(360.ms));
    });
    yield [
      sitter.gaze(Offset.zero, ref.pace(200.ms)),
      _shoe(0, ref.pace(240.ms)),
    ].all();
    yield sitter.turned(1, ref.pace(420.ms), curve: Curves.easeInOutCubic);
    yield wait(ref.pace(360.ms));
  }
}

class _InterviewPage extends StatelessWidget {
  const _InterviewPage(this.guest);

  final Guest guest;

  @override
  Widget build(BuildContext context) => Theatre(
    builder: (context, ref, size) {
      final unit = size.unit;
      final upright = size.upright;
      final statement = Statement.of(guest);
      final answered = ref.watch(_answered[guest]!);
      final frame = upright
          ? Rect.fromCenter(
              center: Offset(size.width / 2, size.height * 0.30),
              width: math.min(620 * unit, size.height * 0.36),
              height: math.min(790 * unit, size.height * 0.46),
            )
          : Rect.fromCenter(
              center: Offset(size.width * 0.255, size.height * 0.487),
              width: 686 * unit,
              height: 875 * unit,
            );
      final words = upright
          ? Rect.fromLTRB(
              size.width * 0.08,
              size.height * 0.60,
              size.width * 0.92,
              size.height * 0.84,
            )
          : Rect.fromCenter(
              center: Offset(size.width * 0.71, size.height * 0.46),
              width: math.min(860 * unit, size.width * 0.5),
              height: 360 * unit,
            );
      final name = upright
          ? Rect.fromLTRB(0, size.height * 0.545, size.width, size.height * 0.6)
          : Rect.fromCenter(
              center: Offset(size.width * 0.71, size.height * 0.71),
              width: 500 * unit,
              height: 100 * unit,
            );
      final lift = ref.watch(_shoe);
      final shoe = Rect.fromCenter(
        center:
            frame.bottomRight + Offset(-70 * unit, -(80 + 46 * lift) * unit),
        width: 220 * unit,
        height: 150 * unit,
      );
      final show = context.show;
      final ask = answered < 0.5 ? show?.nextStage : null;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fromRect(
            rect: frame,
            child: SlotBox(witness, depth: SlotDepth.inPage),
          ),
          if (guest == Guest.otto && lift > 0)
            Positioned.fromRect(
              rect: shoe,
              child: Opacity(
                opacity: lift.clamp(0, 1),
                child: Transform.rotate(
                  angle: -14.degrees * lift,
                  child: Cutout(
                    design: const Rect.fromLTRB(-70, -50, 74, 50),
                    paint: (canvas) =>
                        paintShoe(canvas, Tint.cream, paw: Tint.lacquer),
                  ),
                ),
              ),
            ),
          Positioned.fromRect(
            rect: name,
            child: Words(
              guest.title,
              style: Serif.bold((upright ? 92 : 78) * unit, color: Tint.brass),
            ),
          ),
          Positioned.fromRect(
            rect: words,
            child: Center(
              child: Opacity(
                opacity: (1 - answered * 2).clamp(0, 1),
                child: Text(
                  guest == Guest.nell
                      ? "Who did you\ndance with?"
                      : statement.question,
                  textAlign: TextAlign.center,
                  style: Serif.bold((upright ? 92 : 88) * unit),
                ),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: words,
            child: Center(
              child: Opacity(
                opacity: (answered * 2 - 1).clamp(0, 1),
                child: Text(
                  switch (guest) {
                    Guest.nell => "“I waltzed\nwith the fox.”",
                    Guest.otto => "“My partner\nwas the fox.”",
                    Guest.pip => "“Nell bowed\nto the hare.”",
                  },
                  textAlign: TextAlign.center,
                  style: Serif.said((upright ? 112 : 120) * unit),
                ),
              ),
            ),
          ),
          if (answered < 0.5) ...[
            Positioned.fromRect(
              rect: frame,
              child: Touch(
                label: "Ask ${guest.title}: ${statement.question}",
                round: true,
                onTap: ask,
              ),
            ),
            Positioned.fromRect(
              rect: words,
              child: Touch(
                label: "Ask ${guest.title}: ${statement.question}",
                onTap: ask,
              ),
            ),
            if (guest == Guest.otto)
              Positioned.fromRect(
                rect: shoe.reachable,
                child: Touch(label: "Ask Otto about his shoe", onTap: ask),
              ),
          ],
          PhotoDesk(corner: size.photoCorner, open: size.photoOpen),
        ],
      );
    },
  );
}
