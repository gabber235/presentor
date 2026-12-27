import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:moon_thief/moon_thief.dart";
import "package:moon_thief/stage.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

extension Play on WidgetTester {
  Future<void> play(Duration time) async {
    await pump();
    for (var left = time; left > Duration.zero; left -= 100.ms) {
      await pump(left < 100.ms ? left : 100.ms);
    }
    await pump();
  }

  Future<Presentor> open(Size size, {bool calm = false}) async {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    if (calm) {
      platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    await pumpWidget(DeckApp(deck: moonThiefDeck));
    await play(1.seconds);
    return widget<PresentationData>(find.byType(PresentationData)).presentor;
  }

  Finder control(String label) => find.byWidgetPredicate(
    (widget) => widget is Touch && widget.label.startsWith(label),
    description: label,
  );

  Future<void> choose(String label, {Duration? time}) async {
    final button = control(label).first;
    final size = getSize(button);
    expect(
      size.shortestSide,
      greaterThanOrEqualTo(48),
      reason: "$label must have room for a fingertip",
    );
    await tap(button);
    await play(time ?? 1.seconds);
  }
}

void main() {
  setUpAll(() => loadAppFonts(package: "moon_thief"));
  setUp(Playthrough.forgetShared);

  testWidgets("Play every scene, revisit every clue and start a fresh game", (
    tester,
  ) async {
    final show = await tester.open(const Size(1280, 720));
    Future<void> next(int slide, int step) async {
      show.nextStage();
      await tester.play(6.seconds);
      expect(
        show.position.value,
        PresentationPosition(slide, step),
        reason: "Advance should reach slide ${slide + 1}, step ${step + 1}",
      );
    }

    await tester.dragFrom(const Offset(380, 300), const Offset(-160, 0));
    await tester.play(400.ms);
    expect(
      show.currentSlideIndex,
      0,
      reason: "Looking around the garden should stay outside",
    );
    await tester.choose("Go in through", time: 4.seconds);
    await next(1, 1);
    await tester.choose("Look at the stand");
    await tester.choose("Look at the camera");
    await next(2, 0);
    await tester.choose("Move the thumb");
    await next(3, 0);
    for (final mask in Mask.values) {
      await tester.choose("Hold the ${mask.name}");
      expect(
        show.signals.read(held),
        mask,
        reason: "Compare this outline to the ears",
      );
      await tester.choose("Put the photograph");
    }
    await next(3, 1);
    await next(3, 2);
    for (final guest in Guest.values) {
      await next(4 + guest.index, 0);
      await tester.choose("Look at the photograph");
      await tester.choose("Put the photograph");
      await tester.choose(
        guest == Guest.otto ? "Ask Otto about" : "Ask ${guest.title}",
        time: 2.seconds,
      );
      expect(
        show.position.value,
        PresentationPosition(4 + guest.index, 1),
        reason: "The interview should hold on ${guest.title}'s answer",
      );
    }
    await next(7, 0);
    await tester.choose("Otto. Turn");
    await tester.choose("Otto said");
    await tester.choose("Yes, accuse", time: 3.seconds);
    await next(8, 1);
    await next(9, 0);
    await tester.choose("Pull the cord", time: 3.seconds);
    expect(
      show.position.value,
      const PresentationPosition(9, 1),
      reason: "The boat should be sailing under the moon",
    );
    await tester.choose("Start a fresh game");
    expect(
      show.signals.read(guess),
      isNull,
      reason: "The thief is unknown again",
    );
    expect(
      show.signals.read(opened),
      0,
      reason: "The next audience starts with no print",
    );
    show.jumpTo(const PresentationPosition(9, 1));
    await tester.play(1.seconds);
    for (final slide in [9, 8, 7, 6, 5, 4, 3, 2, 1, 0]) {
      final steps = show.playthrough.steps(slide);
      for (var step = steps.length - 1; step >= 0; step--) {
        expect(
          show.position.value,
          PresentationPosition(slide, step),
          reason: "Back should visit slide ${slide + 1}, step ${step + 1}",
        );
        if (slide == 0 && step == 0) break;
        show.previousStage();
        await tester.play(300.ms);
      }
    }
  });

  testWidgets("Tugging the cord opens the sea and the boat accepts a tap", (
    tester,
  ) async {
    final show = await tester.open(const Size(390, 844));
    show.jumpTo(const PresentationPosition(9, 0));
    await tester.play(1.seconds);
    await tester.drag(tester.control("Pull the cord"), const Offset(0, 80));
    await tester.play(3.seconds);
    expect(
      show.position.value,
      const PresentationPosition(9, 1),
      reason: "A tug on the tassel should open the curtains",
    );
    await tester.drag(tester.control("Rock the boat"), const Offset(100, 0));
    await tester.play(1.seconds);
    expect(
      show.position.value,
      const PresentationPosition(9, 1),
      reason: "Rocking the boat should leave it sailing",
    );
    await tester.choose("Rock the boat");
    await tester.choose("Start a fresh game");
    expect(
      show.position.value,
      PresentationPosition.start,
      reason: "The arrow starts at Moth House",
    );
  });

  testWidgets("A swipe uncovers the ears and the details return to the print", (
    tester,
  ) async {
    final show = await tester.open(const Size(390, 844));
    show.jumpTo(const PresentationPosition(2, 0));
    await tester.play(2.seconds);
    await tester.drag(tester.control("Move the thumb"), const Offset(-95, 85));
    await tester.play(1.seconds);
    expect(
      show.position.value,
      const PresentationPosition(2, 1),
      reason: "Sliding the thumb away must reveal the photograph",
    );
    for (final label in ["Look closer at the star", "Look closer at what"]) {
      await tester.choose(label);
      expect(
        show.signals.read(closeUp),
        1,
        reason: "$label must magnify the detail",
      );
      await tester.choose("Step back");
      expect(show.signals.read(closeUp), 0, reason: "The whole print returns");
    }
  });

  testWidgets("A collection of slides can play through without a player", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Presentation(slides: moonThiefDeck.slides, initialSlide: 7),
      ),
    );
    await tester.play(2.seconds);
    final show = tester
        .widget<PresentationData>(find.byType(PresentationData))
        .presentor;
    for (var i = 0; i < 3 && show.currentSlideIndex == 7; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.play(1.seconds);
    }
    expect(
      show.currentSlideIndex,
      8,
      reason: "A linear playback must reach the proof",
    );
    expect(
      show.signals.read(guess),
      isNull,
      reason: "Linear playback cannot invent a guess",
    );
  });

  testWidgets("Advance at the lineup keeps asking until a visitor agrees", (
    tester,
  ) async {
    final show = await tester.open(const Size(1024, 768));
    show.jumpTo(const PresentationPosition(7, 0));
    await tester.play(2.seconds);
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.play(1.seconds);
      expect(show.currentSlideIndex, 7, reason: "Advance must wait for Yes");
      expect(
        show.signals.read(guess),
        isNull,
        reason: "Nobody has been accused",
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.play(1.seconds);
    expect(
      find.text("“I waltzed with the fox.”"),
      findsOneWidget,
      reason: "Advance focuses Nell so Enter turns her portrait",
    );
  });

  for (final guest in Guest.values) {
    testWidgets(
      "Accusing ${guest.title} leads to the same proof and a fresh choice",
      (tester) async {
        final show = await tester.open(
          const Size(390, 844),
          calm: guest == Guest.pip,
        );
        show.jumpTo(const PresentationPosition(7, 0));
        await tester.play(2.seconds);
        await tester.choose("${guest.title}. Turn");
        expect(
          find.text("“${Statement.of(guest).answer}”"),
          findsOneWidget,
          reason: "The engraving repeats the testimony",
        );
        await tester.choose("Look at the photograph");
        await tester.choose("Put the photograph away");
        await tester.choose("${guest.title} said");
        await tester.choose("Go back");
        expect(
          find.text("Who took the moon?"),
          findsOneWidget,
          reason: "Cancel restores all suspects",
        );
        await tester.choose("${guest.title}. Turn");
        await tester.choose("${guest.title} said");
        await tester.choose("Yes, accuse", time: 3.seconds);
        expect(
          show.signals.read(guess),
          guest,
          reason: "Only Yes locks the choice",
        );
        expect(
          show.position.value,
          const PresentationPosition(8, 0),
          reason: "Confirming opens the verdict",
        );
        expect(
          find.textContaining(Verdict.of(guest).words),
          findsOneWidget,
          reason: "The verdict must answer this accusation",
        );
        show.nextStage();
        await tester.play(6.seconds);
        for (final sitter in sitters.values) {
          expect(
            show.signals.read(sitter.frame.presence),
            1,
            reason: "The proof needs all three faces at full brightness",
          );
        }
        await tester.choose("Hold the photograph against the hare");
        await tester.choose("Put the photograph away");
        show.previousStage();
        await tester.play(1.seconds);
        show.previousStage();
        await tester.play(1.seconds);
        expect(
          find.text("Who took the moon?"),
          findsOneWidget,
          reason: "Back restores the lineup",
        );
        expect(
          show.signals.read(guess),
          isNull,
          reason: "Back must release the previous guess",
        );
        final next = Guest.values[(guest.index + 1) % Guest.values.length];
        await tester.choose("${next.title}. Turn");
        await tester.choose("${next.title} said");
        await tester.choose("Yes, accuse", time: 3.seconds);
        expect(
          find.textContaining(Verdict.of(next).words),
          findsOneWidget,
          reason: "The second accusation must have its own verdict",
        );
      },
    );
  }
}
