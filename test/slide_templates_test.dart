import "dart:convert";

import "package:clock/clock.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _pixel = MemoryImage(
  base64Decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=",
  ),
);

extension on WidgetTester {
  /// How visible [text] is: the running heading as far as it has typed it
  /// and come on stage, any other text as far as the opacities around it
  /// let it show.
  double visibility(String text) {
    final signals = widget<PresentationData>(
      find.byType(PresentationData).first,
    ).signals;
    final typing = signals.read(runningHeading.letters.typing);
    if (typing.text == text) {
      return typing.progress * signals.read(runningHeading.presence);
    }
    expect(
      find.text(text),
      findsOneWidget,
      reason: "\"$text\" should be on the slide",
    );
    // A view of an actor is as opaque as its world paints it, which counts
    // the presence of every actor it stands in.
    final painted = <RenderObject, double>{};
    for (final world in allRenderObjects.whereType<RenderWorld>()) {
      world.visitPainted((view, opacity) => painted[view] = opacity);
    }
    var visibility = 1.0;
    for (RenderObject? node = renderObject(find.text(text)); node != null;) {
      if (node case RenderOpacity(:final opacity)) visibility *= opacity;
      if (node.parent is RenderWorld) return visibility * (painted[node] ?? 0);
      node = node.parent;
    }
    return visibility;
  }

  /// Pumps four seconds of frames, longer than any stage of a template
  /// takes to come to rest.
  Future<void> settle() async {
    for (var frame = 0; frame < 250; frame++) {
      await pump(16.ms);
    }
  }

  Future<void> present(Slide slide) async {
    view.physicalSize = const Size(1920, 1080);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);

    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Presentation(key: UniqueKey(), slides: [slide]),
      ),
    );
    await settle();
  }

  Future<void> click() async {
    await sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle();
  }
}

void main() {
  testWidgets("bullet slide staggers every bullet in without input", (
    tester,
  ) async {
    await tester.present(
      BulletPointSlide(
        id: "BulletPointSlide",
        title: "Title",
        bullets: const ["One", "Two"],
      ),
    );

    for (final text in ["Title", "One", "Two"]) {
      expect(
        tester.visibility(text),
        greaterThan(0.99),
        reason: "\"$text\" should be visible once the staggered reveal ends",
      );
    }
  });

  testWidgets("bullet slide can reveal one bullet per click", (tester) async {
    await tester.present(
      BulletPointSlide(
        id: "BulletPointSlide",
        title: "Title",
        bullets: const ["One", "Two"],
        reveal: Reveal.perClick,
      ),
    );

    expect(
      [tester.visibility("Title"), tester.visibility("One")],
      everyElement(greaterThan(0.99)),
      reason: "The first bullet should follow the title without a click",
    );
    expect(
      tester.visibility("Two"),
      equals(0),
      reason: "The second bullet should wait for a click",
    );

    await tester.click();
    expect(
      tester.visibility("Two"),
      greaterThan(0.99),
      reason: "A click should reveal the second bullet",
    );
  });

  testWidgets("comparison slide reveals one row per click", (tester) async {
    await tester.present(
      ComparisonSlide(
        id: "ComparisonSlide",
        title: "Comparison",
        left: "Left",
        right: "Right",
        rows: const [("One", "L1", "R1"), ("Two", "L2", "R2")],
      ),
    );

    expect(
      [tester.visibility("Left"), tester.visibility("Right")],
      everyElement(greaterThan(0.99)),
      reason: "The card with both headers should enter with the slide",
    );
    expect(
      tester.visibility("L1"),
      equals(0),
      reason: "The first row should wait for a click",
    );

    await tester.click();
    expect(
      [tester.visibility("L1"), tester.visibility("R1")],
      everyElement(greaterThan(0.99)),
      reason: "A click should reveal the first row on both sides",
    );
    expect(
      tester.visibility("L2"),
      equals(0),
      reason: "The second row should wait for the next click",
    );

    await tester.click();
    expect(
      [tester.visibility("L2"), tester.visibility("R2")],
      everyElement(greaterThan(0.99)),
      reason: "Another click should reveal the second row",
    );
  });

  testWidgets("text templates show all of their content", (tester) async {
    final cases = <String, (Slide, List<String>)>{
      "section": (
        SectionSlide(
          id: "SectionSlide",
          title: "Networks",
          kicker: "Part B",
          subtitle: "How?",
        ),
        ["Part B", "Networks", "How?"],
      ),
      "two columns": (
        TwoColumnSlide(
          id: "TwoColumnSlide",
          title: "Two sides",
          left: const Text("Left"),
          right: const Text("Right"),
        ),
        ["Two sides", "Left", "Right"],
      ),
      "quote": (
        QuoteSlide(
          id: "QuoteSlide",
          quote: "Learning is doing",
          attribution: "Speaker",
        ),
        ["Learning is doing", "Speaker"],
      ),
      "code": (
        CodeSlide(
          id: "CodeSlide",
          title: "Code",
          code: "int a = 1;\nint b = 2;\n",
        ),
        ["Code", "int a = 1;", "int b = 2;"],
      ),
      "closing": (
        ClosingSlide(
          id: "ClosingSlide",
          title: "Thank you!",
          subtitle: "Questions?",
          details: const ["hello@example.com"],
        ),
        ["Thank you!", "Questions?", "hello@example.com"],
      ),
      "content": (
        ContentSlide(
          id: "ContentSlide",
          title: "Core",
          body: const Text("Middle"),
        ),
        ["Core", "Middle"],
      ),
      "image": (
        ImageSlide(
          id: "ImageSlide",
          image: _pixel,
          title: "Photo",
          caption: "Source: example",
        ),
        ["Photo", "Source: example"],
      ),
    };

    for (final MapEntry(key: name, value: (slide, texts)) in cases.entries) {
      await tester.present(slide);
      for (final text in texts) {
        expect(
          tester.visibility(text),
          greaterThan(0.99),
          reason: "The $name template should reveal \"$text\"",
        );
      }
      expect(
        tester.takeException(),
        isNull,
        reason: "The $name template should lay out without errors",
      );
    }
  });

  testWidgets("code slide can reveal one line per click", (tester) async {
    await tester.present(
      CodeSlide(
        id: "CodeSlide",
        code: "eerste\ntweede",
        reveal: Reveal.perClick,
      ),
    );

    expect(
      tester.visibility("tweede"),
      equals(0),
      reason: "The second line should wait for a click",
    );
    await tester.click();
    expect(
      tester.visibility("tweede"),
      greaterThan(0.99),
      reason: "A click should reveal the next code line",
    );
  });

  testWidgets("splash screen takes its authors and artwork as arguments", (
    tester,
  ) async {
    await tester.present(
      const SplashScreenSlide(
        id: "SplashScreenSlide",
        title: "Talk",
        subtitle: "Intro",
        authors: ["Speaker A", "Speaker B"],
        artwork: Icon(Icons.pets),
      ),
    );

    expect(
      find.text("Speaker A, Speaker B"),
      findsOneWidget,
      reason: "Authors should come from the slide arguments",
    );
    expect(
      find.descendant(
        of: find.byType(TileWall),
        matching: find.byIcon(Icons.pets),
      ),
      findsOneWidget,
      reason: "The artwork should sit in the window of the tile wall",
    );
    expect(
      find.byIcon(Icons.pets),
      findsOneWidget,
      reason: "The artwork should be the widget passed to the slide",
    );

    await tester.present(
      const SplashScreenSlide(
        id: "SplashScreenSlide",
        title: "Talk",
        subtitle: "Intro",
      ),
    );
    expect(
      find.byIcon(Icons.pets),
      findsNothing,
      reason: "Without an artwork the window should stay empty",
    );
    expect(
      find.textContaining("Speaker"),
      findsNothing,
      reason: "Without authors the splash screen should not name anyone",
    );
  });

  testWidgets("splash screen keeps a long word on one line", (tester) async {
    await tester.present(
      const SplashScreenSlide(
        id: "SplashScreenSlide",
        title: "Internationalization",
        subtitle: "Talk",
      ),
    );
    final title = tester.widget<Text>(find.text("Internationalization"));
    final style = title.style!;

    expect(
      tester.getSize(find.text("Internationalization")).height,
      moreOrLessEquals(style.fontSize! * style.height!, epsilon: 1),
      reason: "The title should shrink instead of breaking inside the word",
    );
  });

  testWidgets("splash screen shows the date of the clock", (tester) async {
    await withClock(Clock.fixed(DateTime(2026, 1, 5)), () async {
      await tester.present(
        const SplashScreenSlide(
          id: "SplashScreenSlide",
          title: "Talk",
          subtitle: "Intro",
        ),
      );
    });

    expect(
      find.text("05/01/2026"),
      findsOneWidget,
      reason: "The date should come from the clock, so tests can fix it",
    );
  });

  testWidgets("prompt slide numbers steps", (tester) async {
    await tester.present(
      PromptSlide(
        id: "PromptSlide",
        prompt: "What will you learn?",
        items: const ["First", "Then"],
        marks: PromptItems.steps,
      ),
    );

    expect(
      (tester.visibility("What will you learn?"), tester.visibility("Then")),
      equals((1.0, 1.0)),
      reason: "The prompt and its steps should be shown",
    );
    expect(
      find.byType(StepBadge),
      findsNWidgets(2),
      reason: "Every step should be numbered",
    );
  });

  testWidgets("prompt slide marks points with shapes", (tester) async {
    await tester.present(
      PromptSlide(
        id: "PromptSlide",
        prompt: "What will you learn?",
        items: const ["Something", "More"],
      ),
    );

    expect(
      (
        find.byType(StepBadge).evaluate().length,
        find.byType(Bullet).evaluate().length,
      ),
      equals((0, 2)),
      reason: "Points without an order should get shape bullets",
    );
  });

  testWidgets("card grid gives every item a card, two per row", (tester) async {
    await tester.present(
      CardGridSlide(
        id: "CardGridSlide",
        title: "Why",
        items: const ["a", "b", "c"],
      ),
    );
    final cards = [
      for (final text in ["a", "b", "c"])
        tester.getRect(
          find.ancestor(of: find.text(text), matching: find.byType(SlideCard)),
        ),
    ];

    expect(
      (cards[0].top == cards[1].top, cards[2].top > cards[0].bottom),
      equals((true, true)),
      reason: "The first two cards share a row and the third starts the next",
    );
  });

  testWidgets("a statement poster keeps its text readable", (tester) async {
    const text = "You are all coaches.";
    await tester.present(BigTextSlide(id: "BigTextSlide", text: text));
    final statement = find.byType(LetterText);
    final context = tester.element(statement);
    final poster = tester
        .widgetList<ColoredBox>(
          find.ancestor(of: statement, matching: find.byType(ColoredBox)),
        )
        .first
        .color;

    final color = tester.widget<LetterText>(statement).style!.color!;

    expect(
      contrastRatio(color, poster),
      greaterThanOrEqualTo(3),
      reason: "Large text should stand out on the poster",
    );
    expect(
      context.slide.shapes,
      contains(poster),
      reason: "The poster should take one of the shape colors",
    );
    expect(
      find.byType(SlideFooter),
      findsNothing,
      reason: "A poster fills the slide without a footer",
    );
  });

  testWidgets("content slide centres its body below the heading", (
    tester,
  ) async {
    const body = Key("body");
    await tester.present(
      ContentSlide(
        id: "ContentSlide",
        title: "Core",
        body: const SizedBox(key: body, width: 600, height: 200),
      ),
    );
    final room = tester.getRect(
      find.ancestor(of: find.byKey(body), matching: find.byType(Center)).first,
    );
    final rect = tester.getRect(find.byKey(body));

    expect(
      (rect.center - room.center).distance,
      lessThan(1),
      reason: "The body should sit in the middle of the room under the title",
    );
    expect(
      rect.center.dy,
      greaterThan(540),
      reason: "The body should not crowd the top of the slide",
    );
  });
}
