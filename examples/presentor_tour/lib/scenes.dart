import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/boards.dart";
import "package:presentor_tour/cast.dart";
import "package:presentor_tour/look.dart";
import "package:presentor_tour/mini_slide.dart";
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
  /// in a blink. The turn waits for the running heading to retype, so the
  /// scene's [opening] plays beside it: the cast moves the moment the step
  /// starts.
  @override
  Turn turn(AnimationRef ref) =>
      Turn.fade(duration: turnTime, beside: opening(ref));

  /// What the cast does first, as the page turns and the heading retypes.
  List<Choreographer> opening(AnimationRef ref) => const [];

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
  final design = promptDesign(text);
  final scale = card.width / design.width;
  final at = Offset(
    PromptDesign.padding + caretGap + caretSize / 2,
    design.textTop + design.line / 2,
  );
  return Rect.fromCenter(
    center: card.topLeft + at * scale,
    width: caretSize * scale,
    height: caretSize * scale,
  );
}

/// The prompt about to type [text], none of it typed yet: laid out at
/// [text]'s size already.
Choreographer clearPrompt(String text) =>
    prompt.typing.set(Typing.between("", text, 0, span: promptSpan));

/// Types [text] into the prompt from nothing in [duration], each letter
/// rising in over [promptSpan] letters' time.
Choreographer typePrompt(String text, Duration duration) => prompt.typing(
  Typing(text),
  duration,
  curve: Curves.linear,
  builder: (begin, end) => ClosureTween(
    begin: begin,
    end: end,
    closure: (t) => Typing.between("", text, t, span: promptSpan),
  ),
);

/// Puts every effect of the tour's texts back at its start.
Choreographer resetTexts() => [
  wordmarkText.show(""),
  wordmarkShine.reset(),
  clearPrompt(request),
  spinLineShown.set(0),
  spinCount.reset(),
  spinPulse.reset(),
  spinGlow.reset(),
  presenterNotes.show("The sun goes down."),
].all();

/// [point] of the small talk where the window at [window] shows it: the
/// talk covers the window inside its edge, cut at the sides that stick out.
Offset onWindow(Rect window, Offset point) {
  final edge = math.min(window.shortestSide * 0.112, 7.0);
  final inside = window.deflate(edge);
  final scale = math.max(
    inside.width / miniSize.width,
    inside.height / miniSize.height,
  );
  return inside.center + (point - miniSize.center(Offset.zero)) * scale;
}

/// Where the window shrinks to in scene 7, and grows back from in scene 8:
/// the small talk on the handout's top page while the pages are stacked.
final handoutSlide = Rect.fromLTWH(
  roomCenter.dx - 224,
  roomCenter.dy - 161.5,
  448,
  252,
);

/// How large the back card's offset and the sun are around the prompt
/// card, in the mark's units.
const promptUnit = 3.0;

/// The mark's four pieces fly in on arcs and click into place; the word
/// types in beside them.
class MarkScene extends TourScene {
  const MarkScene();

  @override
  String get id => "MarkScene";

  @override
  String get label => "The mark";

  /// The film loops back to this slide from the empty sky the last one
  /// ends on, so it is there at once: no fade from black at the start, and
  /// no seam when the loop starts over.
  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("presentor", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 2800))
        ..say("This is Presentor.");
      ref.set(skyTime.speed, 1.0);
      ref.set(planetTime.speed, 1.0);
      ref.set(tileTurn, mark.tileTurn - 3.2);
      Rect at(Rect part) => markPart(part, markCenter, markScale);
      yield* ref.all([
        pickedLook.set(0),
        resetTexts(),
        codeFocus.set(0),
        scanned.set(0),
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
        wordmarkText.type("Presentor", 1300.ms, span: 5).delayed(120.ms),
        wordmarkShine.play(1000.ms).delayed(1500.ms),
        stars.fadeIn(duration: 900.ms),
      ]);
    });
  }
}

/// The prompt card: the request typed into the agents.
class AskScene extends TourScene {
  const AskScene();

  @override
  String get id => "AskScene";

  @override
  String get label => "Ask in words";

  @override
  String get heading => "You ask in one sentence";

  @override
  List<Choreographer> opening(AnimationRef ref) {
    final around = aroundCard(promptCard, promptUnit * promptScale);
    final caret = caretStart(promptCard, request);
    return [
      wordmarkText.type("", 500.ms, span: 3),
      wordmark.leave().delayed(400.ms),
      tileTurn(mark.tileTurn + 6.28, 800.ms),
      moveTo(tile, caret, 800.ms, arc: true),
      moveTo(window, promptCard, 900.ms),
      moveTo(backCard, around.back, 900.ms),
      moveTo(sun, around.sun, 900.ms, arc: true),
      markFace(0, 400.ms),
      clearPrompt(request),
      promptFace(1, 500.ms).delayed(450.ms),
      [
        Choreographer.wait(820.ms),
        caretShown.set(1),
        tile.presence(0, 120.ms),
        typePrompt(request, 1700.ms),
      ].sequence(),
    ];
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("ask", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 4400))
        ..say("You tell your agent what you want.");
      yield* ref(runningHeading.play());
    });

    yield* ref.stage("deck", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 3500))
        ..say("And it writes the deck.");
      // The prompt steps aside to the left as the code comes in beside it.
      final side = aroundCard(promptCardSide, promptUnit * promptSideScale);
      yield* ref.all([
        runningHeading.show("Your agent writes the code"),
        codeFocus.set(0),
        moveTo(window, promptCardSide, 800.ms),
        moveTo(backCard, side.back, 800.ms),
        moveTo(sun, side.sun, 800.ms),
        caretShown(0, 300.ms),
        [
          Choreographer.wait(300.ms),
          standAt(codeCard, codeCardSide, presence: 0),
          codeCard.enter(Entrance.pop),
          code.type(talkCode, 2200.ms),
        ].sequence(),
      ]);
    });
  }
}

/// The code on the left, the request turned into the playing slide on the
/// right; one number changes and the slide follows.
class CodeScene extends TourScene {
  const CodeScene();

  @override
  String get id => "CodeScene";

  @override
  String get label => "Code that moves";

  @override
  String get heading => "Change a number, it moves";

  @override
  List<Choreographer> opening(AnimationRef ref) {
    // The code card closes in on the one line that sets the spin, large,
    // over the slide it plays. At spin 1 the planet barely turns.
    return [
      code.highlight(lines: [spinLine]),
      moveTo(codeCard, spinCard, 900.ms),
      codeFocus(1, 900.ms),
      spinLineShown.set(1).delayed(900.ms),
      moveTo(window, windowBig, 900.ms),
      backCard.popOut(400.ms),
      sun.popOut(400.ms),
      promptFace(0, 350.ms),
      planetTime.speed.set(slowSpin),
      slideFace(1, 600.ms).delayed(300.ms),
    ];
  }

  /// How fast the planet turns at spin 1, and at spin 4: from barely
  /// turning to a clear spin.
  static const slowSpin = 0.12;
  static const fastSpin = 5.0;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("plays", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 2800))
        ..say("The slide is code, so it plays the moment it's written.");
      yield* ref(runningHeading.play());
    });

    yield* ref.stage("change_number", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 3000))
        ..say("Change a number, and the slide follows.");
      // The number rolls up from 1 to 4, growing large as it goes; once it
      // lands, the planet speeds up.
      yield* ref.all([
        code.type(
          talkCode.replaceFirst("planet.spin, 1", "planet.spin, 4"),
          Duration.zero,
        ),
        spinGlow.play(300.ms),
        spinCount.play(1100.ms),
        spinPulse.play(1300.ms),
        planetTime
            .speed(fastSpin, 700.ms, curve: Curves.easeIn)
            .delayed(950.ms),
      ]);
    });
  }
}

/// Into the slide: its planet glides aside as the night page comes in,
/// and steps back when the city lights take the focus.
class MotionScene extends TourScene {
  const MotionScene();

  @override
  String get id => "MotionScene";

  @override
  String get label => "Actors between slides";

  @override
  String get heading => "Parts move between slides";

  @override
  List<Choreographer> opening(AnimationRef ref) {
    return [
      codeCard.slideOut(600.ms, offset: Edge.left.offset(120)),
      code.highlight(lines: []),
      moveTo(window, windowRoom, 1000.ms),
      planetTime.speed(1, 1400.ms),
      miniNight(1, 1400.ms, curve: Curves.linear).delayed(900.ms),
    ];
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("actors", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 3600))
        ..say(
          "Things on a slide are actors. They don't vanish on the next slide; "
          "they move.",
        );
      yield* ref(runningHeading.play());
    });

    yield* ref.stage("one_thing_moves", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 2400))
        ..say("And the one thing you talk about is the one thing that moves.");
      yield* ref.all([
        miniLights(1, 1600.ms, curve: Curves.linear),
        miniFocus(1, 1300.ms).delayed(300.ms),
        planetTime.speed(0.35, 1300.ms).delayed(300.ms),
      ]);
    });
  }
}

/// The slide in every colour preset, light and dark; one is picked.
class LooksScene extends TourScene {
  const LooksScene();

  @override
  String get id => "LooksScene";

  @override
  String get label => "Every look";

  @override
  String get heading => "Every look, in step";

  @override
  List<Choreographer> opening(AnimationRef ref) {
    return [
      moveTo(window, looks.at(0), 900.ms),
      miniNight(0, 900.ms),
      miniLights(0, 600.ms),
      miniFocus(0, 900.ms),
      planetTime.speed(1, 900.ms),
      lookGrid.fadeIn(duration: Duration.zero),
      gridShown(1, 1300.ms, curve: Curves.linear).delayed(300.ms),
    ];
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("pick_look", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 2900))
        ..say("Pick a look in one click.");
      yield* ref(runningHeading.play());
    });

    yield* ref.stage("whole_deck", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 2900))
        ..say("Your whole deck changes with it.");
      final picked = looks.at(pickedColumn, pickedRow);
      Rect sunOn(Rect cell) => Rect.fromCircle(
        center: cell.topRight + const Offset(-10, 6),
        radius: 42,
      );
      yield* ref.all([
        standAt(sun, sunOn(picked).shift(const Offset(0, -700))),
        moveTo(sun, sunOn(picked), 600.ms, curve: Curves.easeOutBack),
        gridPicked(1, 1000.ms).delayed(600.ms),
        moveTo(sun, sunOn(windowMiddle), 1000.ms).delayed(600.ms),
        window.presence(0, 300.ms).delayed(600.ms),
        // The picked card has grown into the window's frame; the window takes
        // its place in the same look, so the swap cannot be seen.
        [
          Choreographer.wait(1700.ms),
          moveTo(window, windowMiddle, Duration.zero),
          pickedLook.set(1),
          window.presence(1, Duration.zero),
          lookGrid.leave(duration: Duration.zero),
          sun.popOut(500.ms),
        ].sequence(),
      ]);
    });
  }
}

/// The agent films the slide, finds a label behind the planet and moves
/// it clear.
class ChecksScene extends TourScene {
  const ChecksScene();

  @override
  String get id => "ChecksScene";

  @override
  String get label => "The agent can see";

  @override
  String get heading => "Your agent checks every slide";

  /// Frame [index] of the sheet, row by row.
  static Rect _frame(int index) =>
      frames.at(index % frames.columns, index ~/ frames.columns);

  /// The window's frame in the sheet.
  static Rect get _windowCell => frames.at(windowFrame.column, windowFrame.row);

  /// The lens over frame [index], its glass on the frame's middle. On the
  /// window's frame it stops right of the middle, so the label it finds
  /// shows beside it.
  static Rect _lensOn(int index) => Rect.fromCircle(
    center:
        _frame(index).center +
        (index == windowFrameIndex ? const Offset(150, 30) : Offset.zero),
    radius: lensRadius,
  );

  @override
  List<Choreographer> opening(AnimationRef ref) {
    return [
      scanned.set(0),
      moveTo(window, _windowCell, 900.ms),
      filmStrip.fadeIn(duration: Duration.zero),
      stripShown(1, 1000.ms).delayed(300.ms),
      agentRow.enter(Entrance.pop).delayed(400.ms),
      standAt(
        lens,
        Rect.fromCircle(
          center: logosOverStrip.center,
          radius: lensRadius * 0.4,
        ),
        presence: 0,
      ),
    ];
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("sees", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 5600))
        ..say(
          "Your agent doesn't guess how it looks. It looks at every slide.",
        );
      yield* ref(runningHeading.play());
      // The lens comes out of the agents' logos and looks over each frame in
      // turn: a band of light down it, then a check. The window's frame is
      // last, and there it finds the label behind the planet.
      yield* ref(
        [
          [
            lens.presence(1, 200.ms),
            moveTo(lens, _lensOn(scanOrder.first), 450.ms, arc: true),
          ].all(),
          for (final (step, index) in scanOrder.indexed) ...[
            if (step > 0) moveTo(lens, _lensOn(index), 200.ms),
            if (index == windowFrameIndex)
              lintLabel(1, 300.ms)
            else
              scanned(step + 1.0, 250.ms, curve: Curves.linear),
          ],
        ].sequence(),
      );
    });

    yield* ref.stage("fixes", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 3300))
        ..say("It finds what's wrong, and fixes it.");
      // The agent's tile, just under the label it carries.
      Rect grip(double fixed) => Rect.fromCenter(
        center: onWindow(
          windowZoomed,
          labelAt(const Offset(800, 500), 270, fixed) + const Offset(0, 100),
        ),
        width: 40,
        height: 40,
      );
      yield* ref.all([
        lens.popOut(300.ms),
        agentRow.popOut(300.ms),
        filmStrip.leave(duration: 400.ms),
        moveTo(window, windowZoomed, 700.ms),
        [
          Choreographer.wait(1000.ms),
          standAt(tile, grip(0).shift(const Offset(300, 300)), presence: 0),
          [
            tile.presence(1, 200.ms),
            moveTo(tile, grip(0), 500.ms, arc: true),
          ].all(),
          [
            lintFixed(1, 800.ms, curve: Curves.linear),
            moveTo(tile, grip(1), 800.ms),
          ].all(),
          tile.popOut(300.ms),
        ].sequence(),
      ]);
    });
  }
}

/// On stage: the audience screen and the presenter window, on the web and
/// on the desktop, then the handout.
class PresentScene extends TourScene {
  const PresentScene();

  @override
  String get id => "PresentScene";

  @override
  String get label => "On stage and on paper";

  @override
  String get heading => "Present anywhere";

  @override
  List<Choreographer> opening(AnimationRef ref) {
    // The window becomes the big screen with the audience in front of it,
    // the back card the presenter's laptop with the same slide, the next
    // one, the notes and the clock.
    return [
      lintLabel(0, 300.ms),
      sun.popOut(300.ms),
      presenterNotes.show("The sun goes down."),
      moveTo(window, audienceScreen, 900.ms),
      standAt(audience, audienceRow.shift(const Offset(0, 260)), presence: 0),
      audience.presence(1, 300.ms).delayed(300.ms),
      moveTo(
        audience,
        audienceRow,
        700.ms,
        curve: Curves.easeOutCubic,
      ).delayed(300.ms),
      standAt(
        backCard,
        presenterWindow.shift(const Offset(-700, 0)),
        presence: 0,
      ),
      backCard.presence(1, 400.ms).delayed(200.ms),
      moveTo(backCard, presenterWindow, 900.ms).delayed(200.ms),
      presenterFace(1, 600.ms).delayed(600.ms),
      miniNight(1, 1200.ms).delayed(600.ms),
    ];
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("second_screen", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 4300))
        ..say("Present it on a second screen, with your notes beside it.");
      yield* ref(runningHeading.play());
      // The next slide plays on both screens at once, and the notes follow.
      yield* ref.all([
        miniLights(1, 1200.ms),
        presenterNotes.type("The city lights come on.", 900.ms, span: 3),
      ]);
    });

    yield* ref.stage("web_or_desktop", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 1800))
        ..say("On the web, or as a desktop app.");
      yield* ref.all([
        browserFrame(1, 600.ms),
        appFrame(1, 600.ms).delayed(250.ms),
      ]);
    });

    yield* ref.stage("handout", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 2600))
        ..say("And hand it out after.");
      yield* ref.all([
        backCard.slideOut(600.ms, offset: Edge.left.offset(160)),
        moveTo(audience, audienceRow.shift(const Offset(0, 260)), 500.ms),
        audience.presence(0, 400.ms),
        moveTo(window, handoutSlide, 800.ms),
        browserFrame(0, 400.ms),
        [
          Choreographer.wait(700.ms),
          handout.fadeIn(duration: Duration.zero),
          [window.presence(0, 300.ms), handoutFan(1, 1100.ms)].all(),
        ].sequence(),
      ]);
    });
  }
}

/// The pieces gather into the mark again, and the window opens into the
/// prompt with the setup line.
class SetupScene extends TourScene {
  const SetupScene();

  @override
  String get id => "SetupScene";

  @override
  String get label => "One line";

  @override
  String get heading => "One line to start";

  @override
  List<Choreographer> opening(AnimationRef ref) {
    const scale = 4.6;
    Rect at(Rect part) => markPart(part, roomCenter, scale);
    final around = aroundCard(setupCard, promptUnit);
    return [
      handoutFan(0, 700.ms),
      [
        Choreographer.wait(300.ms),
        moveTo(window, handoutSlide, Duration.zero),
        [window.presence(1, 250.ms), handout.leave(duration: 300.ms)].all(),
        [
          moveTo(window, at(mark.front), 700.ms, arc: true),
          // Back in the deck's own look, as the mark is drawn in it.
          pickedLook(0, 900.ms),
          slideFace(0, 500.ms),
          markFace(1, 500.ms).delayed(400.ms),
          presenterFace(0, Duration.zero),
          appFrame(0, Duration.zero),
          standAt(backCard, at(mark.back).shift(const Offset(-900, 300))),
          moveTo(backCard, at(mark.back), 700.ms, arc: true),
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
        Choreographer.wait(150.ms),
        clearPrompt(setupLine),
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
        typePrompt(setupLine, 1900.ms),
      ].sequence(),
    ];
  }

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one_line", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 6500))
        ..say("Want one? Give your agent one line.");
      yield* ref(runningHeading.play());
    });

    yield* ref.stage("thanks", (ref) sync* {
      ref
        ..plan(const Duration(milliseconds: 3000))
        ..say("Thanks for watching.");
      // The stage clears to the empty sky the first slide starts from, so
      // the film loops without a seam.
      yield* ref.all([
        credit.enter(Entrance.item),
        [
          Choreographer.wait(1500.ms),
          [
            runningHeading.erase,
            window.popOut(500.ms),
            backCard.popOut(500.ms).delayed(80.ms),
            sun.popOut(500.ms).delayed(160.ms),
            credit.leave(duration: 500.ms),
            stars.leave(duration: 900.ms).delayed(300.ms),
          ].all(),
        ].sequence(),
      ]);
    });
  }
}
