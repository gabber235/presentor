import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/boards.dart";
import "package:presentor_tour/cast.dart";
import "package:presentor_tour/world.dart";

// The eight scenes of the tour, each a chapter that starts where the last
// one left the cast. The film is silent and plays by itself: every step
// plans how long it stays up. See docs/drive/presentor-tour/story.md.

/// How long a page takes to turn.
const turnTime = Duration(milliseconds: 100);

/// What every scene shares: the page is only the running heading's row,
/// no footer, and the cast keeps moving between steps.
abstract class TourScene extends Slide {
  const TourScene();

  @override
  bool get hasFooter => false;

  @override
  bool get movesWhileWaiting => true;

  /// The page is only the heading's row over the same sky, so it turns
  /// in a blink: the cast moves the moment the step starts.
  @override
  Turn turn(AnimationRef ref) => const Turn.fade(duration: turnTime);

  @override
  Widget build(BuildContext context) => heading == null
      ? const SizedBox.expand()
      : const SlideFrame.titled(child: SizedBox.expand());
}

/// Puts [actor] on stage at [place] at once, as far there as [presence],
/// at its own size again after an earlier `popOut` shrank it.
Choreographer standAt(BoxActor actor, Rect place, {double presence = 1}) => [
  actor.to(Place.rect(place), Duration.zero),
  actor.transition.transform.set(Matrix4.identity()),
  actor.fadeIn(duration: Duration.zero),
  if (presence != 1) actor.presence(presence, Duration.zero),
].sequence();

/// Moves [actor] to [place].
Choreographer moveTo(
  BoxActor actor,
  Rect place,
  Duration duration, {
  bool arc = false,
  Curve curve = Curves.easeInOutCubic,
}) => actor.to(Place.rect(place), duration, arc: arc, curve: curve);

/// The mark's parts at [scale] around [center].
Rect markPart(Rect part, Offset center, double scale) =>
    mark.place(part, center, scale);

/// Where the caret starts in a prompt card at [card] typing [text]: the
/// start of its first line.
Rect caretStart(Rect card, String text) {
  final lineMiddle = text == setupLine ? 180.0 : 190.0;
  return Rect.fromCenter(
    center: Offset(card.left + 81, card.top + lineMiddle),
    width: 30,
    height: 30,
  );
}

/// How large the back card's offset and the sun are around the prompt
/// card, in the mark's units.
const promptUnit = 3.0;

/// The mark's four pieces fly in on arcs and click into place; the word
/// types in beside them.
class MarkScene extends TourScene {
  const MarkScene();

  @override
  String get label => "The mark";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 6500))
      ..say("This is Presentor.");
    ref.set(skyTime.speed, 1.0);
    ref.set(planetTime.speed, 1.0);
    ref.set(tileTurn, mark.tileTurn - 3.2);
    Rect at(Rect part) => markPart(part, markCenter, markScale);
    yield* ref.all([
      stars.fadeIn(duration: Duration.zero),
      standAt(backCard, at(mark.back).shift(const Offset(-900, 420))),
      standAt(window, at(mark.front).shift(const Offset(-400, 700))),
      standAt(tile, at(mark.tile).shift(const Offset(500, 700))),
      standAt(sun, at(mark.sun).shift(const Offset(380, -700))),
      wordmark.fadeIn(duration: Duration.zero),
    ]);
    yield* ref.all([
      moveTo(
        backCard,
        at(mark.back),
        1000.ms,
        arc: true,
        curve: Curves.easeOutCubic,
      ),
      moveTo(
        window,
        at(mark.front),
        1000.ms,
        arc: true,
        curve: Curves.easeOutCubic,
      ).delayed(220.ms),
      markFace(1, 500.ms).delayed(900.ms),
      moveTo(
        tile,
        at(mark.tile),
        900.ms,
        arc: true,
        curve: Curves.easeOutCubic,
      ).delayed(520.ms),
      tileTurn(
        mark.tileTurn,
        900.ms,
        curve: Curves.easeOutBack,
      ).delayed(520.ms),
      moveTo(
        sun,
        at(mark.sun),
        900.ms,
        curve: Curves.easeOutBack,
      ).delayed(820.ms),
      wordmarkText.type("Presentor", 900.ms).delayed(1500.ms),
    ]);
    yield* ref.waitForInput();
  }
}

/// The prompt card: the request typed into the agents.
class AskScene extends TourScene {
  const AskScene();

  @override
  String get label => "Ask in words";

  @override
  String get heading => "Ask";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 6000))
      ..say("You tell your agent what you want.");
    final around = aroundCard(promptCard, promptUnit);
    final caret = caretStart(promptCard, request);
    yield* ref.all([
      runningHeading.play(),
      wordmarkText.type("", 380.ms),
      wordmark.leave(),
      tileTurn(mark.tileTurn + 6.28, 800.ms),
      moveTo(tile, caret, 800.ms, arc: true),
      moveTo(window, promptCard, 900.ms),
      moveTo(backCard, around.back, 900.ms),
      moveTo(sun, around.sun, 900.ms, arc: true),
      markFace(0, 400.ms),
      promptFace(1, 500.ms).delayed(450.ms),
      [
        Choreographer.wait(820.ms),
        caretShown.set(1),
        tile.presence(0, 120.ms),
        promptTyped(request.length.toDouble(), 2200.ms, curve: Curves.linear),
      ].sequence(),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 5500))
      ..say("And it writes the deck.");
    final up = aroundCard(promptCardUp, promptUnit * 0.62);
    yield* ref.all([
      moveTo(window, promptCardUp, 800.ms),
      moveTo(backCard, up.back, 800.ms),
      moveTo(sun, up.sun, 800.ms),
      caretShown(0, 300.ms),
      [
        Choreographer.wait(300.ms),
        standAt(codeCard, codeCardDown, presence: 0),
        codeCard.enter(Entrance.pop),
        code.type(talkCode, 3200.ms),
      ].sequence(),
    ]);
    yield* ref.waitForInput();
  }
}

/// The code on the left, the request turned into the playing slide on the
/// right; one number changes and the slide follows.
class CodeScene extends TourScene {
  const CodeScene();

  @override
  String get label => "Code that moves";

  @override
  String get heading => "Code";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 5000))
      ..say("The slide is code, so it plays the moment it's written.");
    yield* ref.all([
      runningHeading.play(),
      moveTo(codeCard, codeCardLeft, 900.ms),
      moveTo(window, windowRight, 900.ms),
      backCard.popOut(400.ms),
      sun.popOut(400.ms),
      promptFace(0, 350.ms),
      slideFace(1, 600.ms).delayed(300.ms),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 6000))
      ..say("Change a number, and the slide follows.");
    yield* ref.all([
      code.highlight(lines: [spinLine]),
      code
          .type(
            talkCode.replaceFirst("planet.spin, 1", "planet.spin, 4"),
            500.ms,
          )
          .delayed(600.ms),
      planetTime.speed(4, 900.ms).delayed(1100.ms),
    ]);
    yield* ref.waitForInput();
  }
}

/// Into the slide: its planet glides aside as the night page comes in,
/// and steps back when the city lights take the focus.
class MotionScene extends TourScene {
  const MotionScene();

  @override
  String get label => "Actors between slides";

  @override
  String get heading => "It moves";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 6500))
      ..say(
        "Things on a slide are actors. They don't vanish on the next slide; "
        "they move.",
      );
    yield* ref.all([
      runningHeading.play(),
      codeCard.slideOut(600.ms, offset: Edge.left.offset(120)),
      code.highlight(lines: []),
      moveTo(window, windowRoom, 1000.ms),
      planetTime.speed(1, 1400.ms),
      miniNight(1, 1600.ms, curve: Curves.linear).delayed(1300.ms),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 5000))
      ..say("And the one thing you talk about is the one thing that moves.");
    yield* ref.all([
      miniLights(1, 2000.ms, curve: Curves.linear),
      miniFocus(1, 1600.ms).delayed(300.ms),
      planetTime.speed(0.35, 1600.ms).delayed(300.ms),
    ]);
    yield* ref.waitForInput();
  }
}

/// The slide in every colour preset, light and dark; one is picked.
class LooksScene extends TourScene {
  const LooksScene();

  @override
  String get label => "Every look";

  @override
  String get heading => "Every look";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 5500))
      ..say("Pick a look in one click.");
    yield* ref.all([
      runningHeading.play(),
      moveTo(window, looks.at(0), 900.ms),
      miniNight(0, 900.ms),
      miniLights(0, 600.ms),
      miniFocus(0, 900.ms),
      planetTime.speed(1, 900.ms),
      lookGrid.fadeIn(duration: Duration.zero),
      gridShown(1, 1500.ms, curve: Curves.linear).delayed(500.ms),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 5500))
      ..say("Your whole deck changes with it.");
    final picked = looks.at(pickedColumn, pickedRow);
    Rect sunOn(Rect cell) => Rect.fromCircle(
      center: cell.topRight + const Offset(-10, 6),
      radius: 42,
    );
    yield* ref.all([
      standAt(sun, sunOn(picked).shift(const Offset(0, -700))),
      moveTo(sun, sunOn(picked), 700.ms, curve: Curves.easeOutBack),
      gridPicked(1, 1200.ms).delayed(800.ms),
      moveTo(sun, sunOn(windowMiddle), 1200.ms).delayed(800.ms),
      window.presence(0, 500.ms).delayed(800.ms),
      [
        Choreographer.wait(2200.ms),
        moveTo(window, windowMiddle, Duration.zero),
        [
          window.presence(1, 700.ms),
          lookGrid.leave(),
          sun.popOut(500.ms),
        ].all(),
      ].sequence(),
    ]);
    yield* ref.waitForInput();
  }
}

/// The agent films the slide, finds a label behind the planet and moves
/// it clear.
class ChecksScene extends TourScene {
  const ChecksScene();

  @override
  String get label => "The agent can see";

  @override
  String get heading => "It sees";

  /// Where the sun looks at frame [index] of the strip.
  static Rect _lookAt(int index) => Rect.fromCircle(
    center: frames.at(index).topCenter + const Offset(0, -34),
    radius: 22,
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 5500))
      ..say("Your agent doesn't guess how it looks. It films every slide.");
    yield* ref.all([
      runningHeading.play(),
      moveTo(window, frames.at(middleFrame), 900.ms),
      filmStrip.fadeIn(duration: Duration.zero),
      stripShown(1, 1200.ms).delayed(500.ms),
      agentRow.enter(Entrance.pop).delayed(900.ms),
      standAt(sun, _lookAt(0), presence: 0).delayed(1200.ms),
    ]);
    final sweep = ref.loop(
      () => [
        sun.presence(1, 200.ms),
        for (var index = 1; index < frames.columns; index++)
          moveTo(sun, _lookAt(index), 650.ms),
        for (var index = frames.columns - 2; index >= 0; index--)
          moveTo(sun, _lookAt(index), 650.ms),
      ].sequence(),
    );
    yield sweep;
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 7000))
      ..say("It finds what's wrong, and fixes it.");
    ref.cancel(sweep);
    final label = Rect.fromCenter(
      center: windowZoomed.topLeft + const Offset(660, 340),
      width: 30,
      height: 30,
    );
    final corner = Rect.fromCircle(
      center: windowZoomed.topRight + const Offset(-22, 8),
      radius: 42,
    );
    yield* ref.all([
      moveTo(sun, corner, 800.ms, arc: true),
      moveTo(agentRow, logosOverZoom, 800.ms),
      stripDimmed(1, 600.ms),
      moveTo(window, windowZoomed, 800.ms),
      lintLabel(1, 400.ms).delayed(900.ms),
      [
        Choreographer.wait(1500.ms),
        standAt(tile, label.shift(const Offset(300, 300)), presence: 0),
        [
          tile.presence(1, 200.ms),
          moveTo(tile, label, 600.ms, arc: true),
        ].all(),
        [
          lintFixed(1, 900.ms),
          moveTo(tile, label.shift(const Offset(177, -195)), 900.ms),
        ].all(),
        tile.popOut(300.ms),
        Choreographer.wait(700.ms),
        [
          moveTo(window, frames.at(middleFrame), 800.ms),
          moveTo(agentRow, logosOverStrip, 800.ms),
          moveTo(sun, _lookAt(middleFrame), 800.ms, arc: true),
          stripDimmed(0, 600.ms),
          lintLabel(0, 400.ms),
        ].all(),
      ].sequence(),
    ]);
    yield* ref.waitForInput();
  }
}

/// On stage: the audience screen and the presenter window, on the web and
/// on the desktop, then the handout.
class PresentScene extends TourScene {
  const PresentScene();

  @override
  String get label => "On stage and on paper";

  @override
  String get heading => "Present";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 5000))
      ..say("Present it on a second screen, with your notes beside it.");
    yield* ref.all([
      runningHeading.play(),
      stripShown(0, 600.ms),
      agentRow.popOut(400.ms),
      sun.popOut(300.ms),
      moveTo(window, audienceScreen, 900.ms),
      standAt(
        backCard,
        presenterWindow.shift(const Offset(-700, 0)),
        presence: 0,
      ),
      backCard.presence(1, 400.ms).delayed(200.ms),
      moveTo(backCard, presenterWindow, 900.ms).delayed(200.ms),
      presenterFace(1, 600.ms).delayed(600.ms),
      filmStrip.leave().delayed(600.ms),
      miniNight(1, 1500.ms).delayed(1200.ms),
      miniLights(1, 1500.ms).delayed(2000.ms),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 4000))
      ..say("On the web, or as a desktop app.");
    yield* ref.all([
      browserFrame(1, 600.ms),
      appFrame(1, 600.ms).delayed(250.ms),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 5000))
      ..say("And hand it out after.");
    final page = Rect.fromLTWH(
      roomCenter.dx - 178,
      roomCenter.dy - 128,
      356,
      200,
    );
    yield* ref.all([
      backCard.slideOut(600.ms, offset: Edge.left.offset(160)),
      moveTo(window, page, 800.ms),
      browserFrame(0, 400.ms),
      [
        Choreographer.wait(700.ms),
        handout.fadeIn(duration: Duration.zero),
        [window.presence(0, 300.ms), handoutFan(1, 1300.ms)].all(),
      ].sequence(),
    ]);
    yield* ref.waitForInput();
  }
}

/// The pieces gather into the mark again, and the window opens into the
/// prompt with the setup line.
class SetupScene extends TourScene {
  const SetupScene();

  @override
  String get label => "One line";

  @override
  String get heading => "One line";

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    ref
      ..plan(const Duration(milliseconds: 8000))
      ..say("Want one? Give your agent one line.");
    const scale = 3.6;
    Rect at(Rect part) => markPart(part, roomCenter, scale);
    final page = Rect.fromLTWH(
      roomCenter.dx - 178,
      roomCenter.dy - 128,
      356,
      200,
    );
    final around = aroundCard(setupCard, promptUnit);
    yield* ref.all([
      runningHeading.play(),
      handoutFan(0, 700.ms),
      [
        Choreographer.wait(600.ms),
        moveTo(window, page, Duration.zero),
        [window.presence(1, 250.ms), handout.leave()].all(),
        [
          moveTo(window, at(mark.front), 900.ms, arc: true),
          slideFace(0, 500.ms),
          markFace(1, 500.ms).delayed(400.ms),
          presenterFace(0, Duration.zero),
          appFrame(0, Duration.zero),
          standAt(backCard, at(mark.back).shift(const Offset(-900, 300))),
          moveTo(backCard, at(mark.back), 900.ms, arc: true),
          standAt(tile, at(mark.tile).shift(const Offset(600, 600))),
          tileTurn(mark.tileTurn - 3.2, Duration.zero),
          moveTo(tile, at(mark.tile), 900.ms, arc: true).delayed(200.ms),
          tileTurn(
            mark.tileTurn,
            900.ms,
            curve: Curves.easeOutBack,
          ).delayed(200.ms),
          standAt(sun, at(mark.sun).shift(const Offset(300, -700))),
          moveTo(
            sun,
            at(mark.sun),
            900.ms,
            curve: Curves.easeOutBack,
          ).delayed(400.ms),
        ].all(),
        Choreographer.wait(500.ms),
        promptText.set(setupLine),
        promptTyped.set(0),
        [
          moveTo(window, setupCard, 900.ms),
          moveTo(backCard, around.back, 900.ms),
          moveTo(sun, around.sun, 900.ms, arc: true),
          moveTo(tile, caretStart(setupCard, setupLine), 800.ms, arc: true),
          markFace(0, 400.ms),
          promptFace(1, 500.ms).delayed(450.ms),
        ].all(),
        caretShown.set(1),
        tile.presence(0, 120.ms),
        promptTyped(setupLine.length.toDouble(), 2600.ms, curve: Curves.linear),
      ].sequence(),
    ]);
    yield* ref.waitForInput();

    ref
      ..plan(const Duration(milliseconds: 6000))
      ..say("Thanks for watching.");
    yield* ref(credit.enter(Entrance.item));
    yield* ref.waitForInput();
  }
}
