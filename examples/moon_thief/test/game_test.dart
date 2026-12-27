import "dart:typed_data";

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:moon_thief/gallery.dart";
import "package:moon_thief/moon_thief.dart";
import "package:moon_thief/stage.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

extension Play on WidgetTester {
  Future<Uint32List> pixels({double scale = 1}) async {
    final boundary = renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    final bytes = await runAsync(() async {
      final image = await boundary.toImage(pixelRatio: scale);
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint32List();
    });
    return bytes!;
  }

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
    (widget) => widget is SlideButton && widget.label.startsWith(label),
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

  for (final slide in [1, 3, 7, 8]) {
    testWidgets("Space presses the focused control on slide ${slide + 1}", (
      tester,
    ) async {
      final show = await tester.open(const Size(1280, 720));
      final position = PresentationPosition(slide);
      show.jumpTo(position);
      await tester.play(1.seconds);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.play(1.seconds);
      expect(
        show.position.value,
        position,
        reason: "The focused button owns Space on slide ${slide + 1}",
      );
      if (slide == 3) {
        expect(
          show.signals.read(opened),
          1,
          reason: "Space should open the photograph",
        );
      }
    });
  }

  testWidgets("Tab draws a visible outline around the photograph", (
    tester,
  ) async {
    const size = Size(1280, 720);
    final show = await tester.open(size);
    show.jumpTo(const PresentationPosition(3));
    await tester.play(1.seconds);
    final before = await tester.pixels();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.pump();
    final after = await tester.pixels();
    final area = size.photoCorner.inflate(18);
    var changed = 0;
    for (var y = area.top.ceil(); y < area.bottom.floor(); y++) {
      for (var x = area.left.ceil(); x < area.right.floor(); x++) {
        final index = y * size.width.toInt() + x;
        if (before[index] != after[index]) changed++;
      }
    }
    expect(
      changed,
      greaterThan(500),
      reason: "The print must leave the focus ring visible",
    );
  });

  testWidgets("Reduced motion keeps the pause after the shutter", (
    tester,
  ) async {
    final show = await tester.open(const Size(1280, 720), calm: true);
    show.jumpTo(const PresentationPosition(1));
    await tester.play(1.seconds);
    show.nextStage();
    await tester.play(1850.ms);
    double question() => tester.widget<Words>(find.byType(Words)).shown;
    expect(
      question(),
      0,
      reason: "The 200 ms pause should keep the question back until 1990 ms",
    );
    await tester.play(250.ms);
    expect(
      question(),
      1,
      reason: "At its cue the question appears without a fade",
    );
  });

  testWidgets("Equal gallery layouts keep the wall painting", (tester) async {
    Future<CustomPainter> wall(double x) async {
      await tester.pumpWidget(
        Gallery.portrait.wall(
          frames: [Rect.fromLTWH(x, 90, 120, 190)],
          quiet: [const Rect.fromLTWH(300, 0, 500, 130)],
        ),
      );
      return tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!;
    }

    final original = await wall(40);
    expect(
      (await wall(40)).shouldRepaint(original),
      isFalse,
      reason: "An equal list of rectangles leaves the wallpaper unchanged",
    );
    expect(
      (await wall(70)).shouldRepaint(original),
      isTrue,
      reason: "The shadow follows a moved frame",
    );
  });

  testWidgets("the front door has room for a fingertip on a phone", (
    tester,
  ) async {
    await tester.open(const Size(390, 844));
    final door = tester.getRect(tester.control("Go in through the lit door"));
    expect(
      door.shortestSide,
      greaterThanOrEqualTo(48),
      reason: "A visitor should be able to tap the lit door at phone size",
    );
  });

  for (final size in [
    const Size(1280, 720),
    const Size(1024, 768),
    const Size(390, 844),
    const Size(360, 640),
  ]) {
    testWidgets("No glints cross the lettering, faces or controls at $size", (
      tester,
    ) async {
      final show = await tester.open(size);
      for (final (slide, stage) in [
        (0, 0),
        (1, 1),
        (3, 0),
        (3, 2),
        (4, 1),
        (5, 1),
        (6, 1),
        (7, 0),
        (8, 1),
        (9, 0),
      ]) {
        show.jumpTo(PresentationPosition(slide, stage));
        await tester.play(1.seconds);
        final regions = [
          for (final type in [
            Text,
            SlideButton,
            if (slide >= 3 && slide <= 8) SlotBox,
          ])
            for (final item
                in find
                    .descendant(
                      of: find.byType(Theatre),
                      matching: find.byType(type),
                    )
                    .evaluate())
              tester
                  .getRect(find.byElementPredicate((e) => e == item))
                  .inflate(4)
                  .intersect(Offset.zero & size),
        ];
        expect(
          regions,
          isNotEmpty,
          reason: "Slide ${slide + 1} must expose its reading areas",
        );
        final before = await tester.pixels();
        await tester.play(800.ms);
        final after = await tester.pixels();
        for (final area in regions) {
          Offset? firstChange;
          for (var y = area.top.ceil(); y < area.bottom.floor(); y++) {
            for (var x = area.left.ceil(); x < area.right.floor(); x++) {
              final pixel = y * size.width.toInt() + x;
              if (before[pixel] != after[pixel]) {
                firstChange ??= Offset(x.toDouble(), y.toDouble());
              }
            }
          }
          expect(
            firstChange,
            isNull,
            reason:
                "The reading area $area on slide ${slide + 1} must stay still",
          );
        }
      }
    });
  }

  for (final (slide, frameArea, first, last) in [
    (4, const Rect.fromLTRB(40, 50, 400, 480), 52, 65),
    (7, const Rect.fromLTRB(410, 155, 550, 385), 1, 49),
  ]) {
    testWidgets(
      "The print and portrait stay visible leaving slide ${slide + 1}",
      (tester) async {
        const size = Size(960, 540);
        final show = await tester.open(size);
        show.jumpTo(PresentationPosition(slide, 1));
        await tester.play(300.ms);
        show.nextStage();
        await tester.pump();
        for (var frame = 1; frame <= last + 20; frame++) {
          await tester.pump(frame.frames - (frame - 1).frames);
          if (frame < first) continue;
          const scale = 0.25;
          final pixels = await tester.pixels(scale: scale);
          int lit(Rect rect) {
            final stride = (size.width * scale).round();
            var count = 0;
            for (
              var y = (rect.top * scale).ceil();
              y < rect.bottom * scale;
              y++
            ) {
              for (
                var x = (rect.left * scale).ceil();
                x < rect.right * scale;
                x++
              ) {
                if ((pixels[y * stride + x] & 255) > 160) count++;
              }
            }
            return count;
          }

          if (frame <= last) {
            expect(
              lit(frameArea),
              greaterThan(80),
              reason: "The portrait must not blink out at frame $frame",
            );
          }
          expect(
            lit(size.photoCorner),
            greaterThan(90),
            reason: "The photograph must stay pinned at frame $frame",
          );
        }
      },
    );
  }

  testWidgets("Each reply appears before its dancers and stays in place", (
    tester,
  ) async {
    final show = await tester.open(const Size(390, 844));
    for (final guest in Guest.values) {
      show.jumpTo(PresentationPosition(4 + guest.index));
      await tester.play(1.seconds);
      show.nextStage();
      await tester.play(switch (guest) {
        Guest.nell => 1200.ms,
        Guest.otto => 950.ms,
        Guest.pip => 1100.ms,
      });
      final reply = find.textContaining("“");
      final words = tester.getRect(reply);
      final stage = tester.getRect(find.byType(Ballroom));
      expect(
        words.bottom,
        lessThan(stage.top),
        reason: "The dancers must stay clear of ${guest.title}'s reply",
      );
      final start = tester.widget<Ballroom>(find.byType(Ballroom));
      expect(
        start.progress,
        0,
        reason: "The words arrive before the curtains open",
      );
      await tester.play(650.ms);
      final moving = tester.widget<Ballroom>(find.byType(Ballroom));
      expect(
        moving.progress,
        inExclusiveRange(0, 1),
        reason: "${guest.title}'s encounter should play once",
      );
      expect(
        tester.getRect(reply),
        words,
        reason: "The words should hold while the partners move",
      );
      await tester.play(2.seconds);
      expect(
        tester.widget<Ballroom>(find.byType(Ballroom)).progress,
        1,
        reason: "The encounter comes to rest",
      );
    }
  });

  testWidgets(
    "Phone controls fill the row and the masks have room to show their shapes",
    (tester) async {
      final show = await tester.open(const Size(390, 844));
      show.jumpTo(const PresentationPosition(3, 0));
      await tester.play(1.seconds);
      for (final mask in Mask.values) {
        expect(
          tester.getSize(tester.control("Hold the ${mask.name}")).width,
          greaterThan(144),
          reason: "Each mask needs a broad silhouette",
        );
      }
      show.jumpTo(const PresentationPosition(7, 0));
      await tester.play(1.seconds);
      for (final guest in Guest.values) {
        final target = tester.getSize(tester.control("${guest.title}. Turn"));
        expect(
          target.width,
          greaterThan(320),
          reason: "The whole row must accept a tap",
        );
        expect(
          target.height,
          greaterThan(150),
          reason: "Each portrait needs a tall row of its own",
        );
        expect(
          tester.widget<Text>(find.text(guest.title)).style!.fontSize,
          greaterThanOrEqualTo(40),
          reason: "Names should be readable at arm's length",
        );
      }
    },
  );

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
        time: 3.seconds,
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

  testWidgets("Dock Next waits for an accusation just like Right", (
    tester,
  ) async {
    final show = await tester.open(const Size(390, 844));
    const lineup = PresentationPosition(7, 1);
    show.jumpTo(lineup);
    await tester.play(2.seconds);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.tapAt(const Offset(195, 840));
    await tester.play(300.ms);
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.play(1.seconds);
    expect(show.position.value, lineup, reason: "The dock must wait for Yes");
    expect(
      show.signals.read(guess),
      isNull,
      reason: "Next cannot choose a suspect",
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
