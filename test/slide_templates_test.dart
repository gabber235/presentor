import "dart:convert";
import "dart:math" as math;

import "package:clock/clock.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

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
    final plain = find.text(text);
    final target = plain.evaluate().isEmpty
        ? find.textContaining(text, findRichText: true)
        : plain;
    expect(target, findsOneWidget, reason: "\"$text\" should be on the slide");
    // A view of an actor is as opaque as its world paints it, which counts
    // the presence of every actor it stands in.
    final painted = <RenderObject, double>{};
    for (final world in allRenderObjects.whereType<RenderWorld>()) {
      world.visitPainted((view, opacity) => painted[view] = opacity);
    }
    var visibility = 1.0;
    for (RenderObject? node = renderObject(target); node != null;) {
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

  /// Everything [slide] shows once it stands still.
  Future<List<Shape>> shapesOf(Slide slide) async {
    final take = await this.take(Deck(title: "Templates", slides: [slide]), 0);
    await take.seek(stage: 0, time: 12.seconds);
    return take.frame().shapes;
  }

  /// The words [slide] has painted or laid out once it stands still, each
  /// with its name and its place.
  Future<List<Shape>> wordsOf(Slide slide) async => [
    for (final shape in await shapesOf(slide))
      if (shape.kind == ShapeKind.text && shape.label != null) shape,
  ];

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
      "quote": (
        QuoteSlide(id: "QuoteSlide", quote: "Less.", attribution: "Someone"),
        ["Less.", "Someone"],
      ),
      "closing": (
        ClosingSlide(
          id: "ClosingSlide",
          title: "Thanks",
          subtitle: "Questions?",
          details: const ["mail@example.com"],
        ),
        ["Thanks", "Questions?", "mail@example.com", PresentorCredit.text],
      ),
      "image": (
        ImageSlide(
          id: "ImageSlide",
          title: "Picture",
          image: _pixel,
          caption: "A dot",
        ),
        ["Picture", "A dot"],
      ),
      "card grid": (
        CardGridSlide(
          id: "CardGridSlide",
          title: "Kinds",
          items: const ["Sea", "Land"],
        ),
        ["Kinds", "Sea", "Land"],
      ),
      "steps": (
        StepsSlide(
          id: "StepsSlide",
          title: "Recipe",
          steps: const ["Mix", "Bake"],
          reveal: Reveal.staggered,
        ),
        ["Recipe", "1", "Mix", "2", "Bake"],
      ),
      "milestones": (
        MilestonesSlide(
          id: "MilestonesSlide",
          title: "History",
          milestones: const [("2019", "Start"), ("2026", "Now")],
        ),
        ["History", "2019", "Start", "2026", "Now"],
      ),
      "big number": (
        BigNumberSlide(id: "BigNumberSlide", number: "7", caption: "seas"),
        ["seas"],
      ),
      "photo": (
        PhotoSlide(
          id: "PhotoSlide",
          image: _pixel,
          title: "Village",
          caption: "In spring",
        ),
        ["Village", "In spring"],
      ),
      "before and after": (
        BeforeAfterSlide(
          id: "BeforeAfterSlide",
          title: "Speed",
          before: "Slow",
          after: "Fast",
        ),
        ["Speed", "Before", "Slow"],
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

  testWidgets("title slide takes its authors and artwork as arguments", (
    tester,
  ) async {
    await tester.present(
      TitleSlide(
        id: "TitleSlide",
        title: "Talk",
        subtitle: "Intro",
        authors: const ["Speaker A", "Speaker B"],
        artwork: const Icon(Icons.pets),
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
      TitleSlide(id: "TitleSlide", title: "Talk", subtitle: "Intro"),
    );
    expect(
      find.byIcon(Icons.pets),
      findsNothing,
      reason: "Without an artwork the window should stay empty",
    );
    expect(
      find.textContaining("Speaker"),
      findsNothing,
      reason: "Without authors the title slide should not name anyone",
    );
  });

  testWidgets("title slide keeps a long word on one line", (tester) async {
    await tester.present(
      TitleSlide(
        id: "TitleSlide",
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

  testWidgets("title slide shows the date of the clock", (tester) async {
    await withClock(Clock.fixed(DateTime(2026, 1, 5)), () async {
      await tester.present(
        TitleSlide(id: "TitleSlide", title: "Talk", subtitle: "Intro"),
      );
    });

    expect(
      find.text("05/01/2026"),
      findsOneWidget,
      reason: "The date should come from the clock, so tests can fix it",
    );
  });

  testWidgets("title slide shows the date it is given, or none", (
    tester,
  ) async {
    await tester.present(
      TitleSlide(id: "TitleSlide", title: "Talk", date: "12 March 2027"),
    );
    expect(
      find.text("12 March 2027"),
      findsOneWidget,
      reason: "A date in words should show as written",
    );

    await tester.present(TitleSlide(id: "TitleSlide", title: "Talk", date: ""));
    expect(
      find.textContaining("20"),
      findsNothing,
      reason: "An empty date should leave the date line out",
    );
  });

  testWidgets("steps slide numbers its steps and waits for a click each", (
    tester,
  ) async {
    await tester.present(
      StepsSlide(
        id: "StepsSlide",
        title: "What will you do?",
        steps: const ["First", "Then"],
      ),
    );

    expect(
      (tester.visibility("1"), tester.visibility("First")),
      equals((1.0, 1.0)),
      reason: "The first step should come with the slide, with its number",
    );
    expect(
      tester.visibility("Then"),
      equals(0),
      reason: "The second step should wait for a click",
    );

    await tester.click();
    expect(
      (tester.visibility("2"), tester.visibility("Then")),
      equals((1.0, 1.0)),
      reason: "A click should bring the second step with its number",
    );
  });

  testWidgets("a few short cards stand side by side and fill the page", (
    tester,
  ) async {
    await tester.present(
      CardGridSlide(
        id: "CardGridSlide",
        title: "Why",
        items: const ["Sea", "Land", "Ice"],
      ),
    );
    final texts = [
      for (final text in ["Sea", "Land", "Ice"])
        tester.getRect(find.text(text)),
    ];

    expect(
      texts.map((rect) => rect.top).toSet(),
      hasLength(1),
      reason: "Three short cards should share one row",
    );
    expect(
      texts.last.left - texts.first.left,
      greaterThan(1000),
      reason: "The row of cards should span the page",
    );
  });

  testWidgets("long cards lie under each other with one text size", (
    tester,
  ) async {
    const items = [
      "Explaining to others deepens your own understanding of it",
      "Doing something works better than listening to someone",
      "What you practise yourself stays with you much longer",
      "Short",
    ];
    await tester.present(
      CardGridSlide(id: "CardGridSlide", title: "Why", items: items),
    );
    final sizes = {
      for (final text in items)
        tester.widget<Text>(find.text(text)).style!.fontSize,
    };

    expect(
      sizes,
      hasLength(1),
      reason: "Every card should have the same text size",
    );
    expect(
      tester.getRect(find.text(items[1])).top,
      greaterThan(tester.getRect(find.text(items[0])).bottom),
      reason: "Long texts should get a row each",
    );
    expect(
      tester.takeException(),
      isNull,
      reason: "Long cards should lay out without overflow",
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

  testWidgets("a big number counts up to the number as it was written", (
    tester,
  ) async {
    final deck = Deck(
      title: "Numbers",
      slides: [
        BigNumberSlide(
          id: "BigNumberSlide",
          number: "€ 12.480,50",
          caption: "per year",
        ),
      ],
    );
    final take = await tester.take(deck, 0);

    await take.seek(stage: 0, time: 400.ms);
    final counting = tester
        .widgetList<Text>(find.textContaining("€"))
        .map((text) => text.data!)
        .toSet()
        .difference({"€ 12.480,50"});
    expect(
      counting.single,
      matches(RegExp(r"^€ (\d{1,3})(\.\d{3})*,\d{2}$")),
      reason: "On the way up the number should keep its sign, marks and cents",
    );

    await take.seek(stage: 0, time: 5.seconds);
    expect(
      tester
          .widgetList<Text>(find.textContaining("€"))
          .map((text) => text.data),
      everyElement(equals("€ 12.480,50")),
      reason: "The number should rest exactly as it was written",
    );
  });

  testWidgets("a number without digits shows as it is", (tester) async {
    await tester.present(
      BigNumberSlide(id: "BigNumberSlide", number: "Zero", caption: "bugs"),
    );

    expect(
      find.text("Zero"),
      findsWidgets,
      reason: "Text that cannot count should simply show",
    );
  });

  testWidgets("the after card opens on a click", (tester) async {
    await tester.present(
      BeforeAfterSlide(
        id: "BeforeAfterSlide",
        title: "Speed",
        before: "Slow",
        after: "Fast",
      ),
    );
    double opened() => tester
        .getSize(
          find
              .ancestor(of: find.text("Fast"), matching: find.byType(ClipRect))
              .first,
        )
        .width;

    expect(
      opened(),
      equals(0),
      reason: "The after card should stay closed until a click",
    );

    await tester.click();
    expect(
      opened(),
      greaterThan(600),
      reason: "The open after card should be as wide as half the page",
    );
  });

  testWidgets("milestones run down when their words do not fit side by side", (
    tester,
  ) async {
    await tester.present(
      MilestonesSlide(
        id: "MilestonesSlide",
        title: "History",
        milestones: const [("2019", "Start"), ("2026", "Now")],
      ),
    );
    expect(
      tester.getRect(find.text("Start")).top,
      equals(tester.getRect(find.text("Now")).top),
      reason: "A few short milestones should stand side by side",
    );

    const long = [
      ("March 2019", "The first tile, a blue square, drawn on a whiteboard"),
      ("June 2020", "Tiles get shapes: rings, halves and quarter circles"),
      ("May 2023", "Light and dark looks share the very same set of tiles"),
      ("July 2024", "Walls of tiles that keep turning while a slide is held"),
      ("May 2025", "Every sea of every planet is exactly one tile wide"),
    ];
    await tester.present(
      MilestonesSlide(
        id: "MilestonesSlide",
        title: "History",
        milestones: long,
      ),
    );
    expect(
      tester.getRect(find.text(long[1].$2)).top,
      greaterThan(tester.getRect(find.text(long[0].$2)).bottom),
      reason: "Long milestones should stand under each other",
    );
  });

  testWidgets("a photo fills the page and keeps drifting while it is held", (
    tester,
  ) async {
    final deck = Deck(
      title: "Photos",
      slides: [PhotoSlide(id: "PhotoSlide", image: _pixel, title: "Village")],
    );
    final take = await tester.take(deck, 0);
    Matrix4 drift() => tester
        .widget<Transform>(
          find.ancestor(
            of: find.byType(Image),
            matching: find.byType(Transform),
          ),
        )
        .transform;

    await take.seek(stage: 0, time: 2.seconds);
    final early = drift();
    expect(
      tester.getSize(find.byType(Image)),
      equals(take.deck.canvasSize),
      reason: "The photo should reach every edge of the page",
    );

    await take.seek(stage: 0, time: 14.seconds);
    expect(
      drift(),
      isNot(equals(early)),
      reason: "The photo should have moved on while the slide was held",
    );
    expect(
      deck.slides.single.movesWhileWaiting,
      isTrue,
      reason: "A drifting photo should keep the slide drawing between clicks",
    );
  });

  testWidgets("an image slide shows the whole picture in its own shape", (
    tester,
  ) async {
    await tester.present(ImageSlide(id: "ImageSlide", image: _pixel));
    final card = tester.getSize(
      find.descendant(
        of: find.byType(PictureCard),
        matching: find.byType(ClipRRect),
      ),
    );

    expect(
      card.width,
      moreOrLessEquals(card.height, epsilon: 1),
      reason: "A square picture should get a square card, not a cropped one",
    );
    expect(
      card.height,
      greaterThan(800),
      reason: "The picture should be as large as the page allows",
    );
  });

  testWidgets("a quote with a picture gives the picture a side of the page", (
    tester,
  ) async {
    await tester.present(
      QuoteSlide(id: "QuoteSlide", quote: "Less.", image: _pixel),
    );
    final picture = tester.getRect(find.byType(Image));

    expect(
      (picture.right, picture.top, picture.bottom),
      equals((1920.0, 0.0, 1080.0)),
      reason: "The picture should reach the top, right and bottom page edge",
    );
    expect(
      tester.getRect(find.text("Less.")).right,
      lessThan(picture.left),
      reason: "The quote should stand beside the picture, not on it",
    );
  });

  testWidgets("a chart draws one value, zeros and values below zero", (
    tester,
  ) async {
    final charts = [
      ChartSlide.bars(id: "one", title: "One", values: const {"Sea": 4}),
      ChartSlide.bars(
        id: "zeros",
        title: "Zeros",
        values: const {"Sea": 0, "Land": 0},
      ),
      ChartSlide.bars(
        id: "below",
        title: "Below",
        values: const {"Sea": -4, "Land": -2.5},
        unit: "%",
      ),
      ChartSlide.lines(
        id: "point",
        title: "Point",
        labels: const ["2026"],
        series: const {
          "Sea": [3],
        },
      ),
      ChartSlide.lines(
        id: "flat",
        title: "Flat",
        labels: const ["2025", "2026"],
        series: const {
          "Sea": [0, 0],
          "Land": [-1, -1],
        },
      ),
    ];
    for (final chart in charts) {
      await tester.present(chart);
      expect(
        tester.takeException(),
        isNull,
        reason: "The chart \"${chart.title}\" should draw without errors",
      );
    }
  });

  testWidgets("a picture says its alt text to who cannot see it", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.present(
      ImageSlide(id: "ImageSlide", image: _pixel, alt: "Four houses on a hill"),
    );

    expect(
      find.bySemanticsLabel("Four houses on a hill"),
      findsOneWidget,
      reason: "A screen reader should hear what the picture shows",
    );
    semantics.dispose();
  });

  testWidgets("a few bullets grow to the size of the heading and no further", (
    tester,
  ) async {
    final take = await tester.take(
      Deck(
        title: "Templates",
        slides: [
          BulletPointSlide(id: "why", title: "Why", bullets: const ["Simple"]),
        ],
      ),
      0,
    );
    await take.seek(stage: 0, time: 12.seconds);
    final bullet = take.frame().shapes.firstWhere(
      (shape) => shape.label == "Simple",
    );
    final heading = tester.element(find.text("Simple")).slide.title.fontSize!;

    expect(
      bullet.fontSize,
      closeTo(heading, 1),
      reason:
          "One bullet has room to be huge, but should stop at the size of "
          "the heading, which leads by its weight and its place",
    );
  });

  testWidgets("bullets without a picture stand beside a wall of tiles", (
    tester,
  ) async {
    await tester.present(
      BulletPointSlide(id: "why", title: "Why", bullets: const ["Simple"]),
    );

    final wall = tester.getRect(find.byType(TileWall));
    expect(
      wall.left,
      greaterThan(tester.getRect(find.text("Simple")).right),
      reason: "The wall should stand beside the points on a wide page",
    );
    expect(
      wall.height,
      greaterThan(600),
      reason: "The wall should fill the height below the heading",
    );
  });

  test("a line chart wants one value per label for every line", () {
    expect(
      () => ChartSlide.lines(
        id: "lines",
        title: "Lines",
        labels: const ["2025", "2026"],
        series: const {
          "Sea": [1, 2, 3],
        },
      ),
      throwsAssertionError,
      reason: "A line with more values than labels has points without a name",
    );
  });

  testWidgets("a chart writes small values apart", (tester) async {
    final bars = await tester.wordsOf(
      ChartSlide.bars(
        id: "small",
        title: "Small",
        values: const {"Sea": 0.001, "Land": 0.002, "Ice": -0.003},
        unit: "%",
      ),
    );
    expect(
      [for (final word in bars) word.label],
      containsAll(["0.001%", "0.002%", "-0.003%"]),
      reason: "Each bar should carry its own value, not a rounded zero",
    );

    final lines = await tester.wordsOf(
      ChartSlide.lines(
        id: "fine",
        title: "Fine",
        labels: const ["2025", "2026"],
        series: const {
          "Sea": [0.001, 0.002],
          "Land": [-0.001, 0.0005],
        },
      ),
    );
    expect(
      [for (final word in lines) word.label],
      containsAll(["-0.001", "0", "0.001", "0.002"]),
      reason: "Each line of the scale should carry its own value",
    );

    final tiny = await tester.wordsOf(
      ChartSlide.bars(
        id: "tiny",
        title: "Tiny",
        values: const {"Sea": 0.0000003, "Land": -0.00000025, "Ice": 0},
      ),
    );
    expect(
      [for (final word in tiny) word.label],
      containsAll(["3e-7", "-2.5e-7", "0"]),
      reason:
          "A value too small to write out should read as a power of ten, "
          "and zero as zero",
    );

    final thirds = await tester.wordsOf(
      ChartSlide.bars(
        id: "thirds",
        title: "Thirds",
        values: const {"Sea": 1 / 3, "Land": 0.125, "Ice": 94.5, "Sky": 620},
      ),
    );
    expect(
      [for (final word in thirds) word.label],
      containsAll(["0.333", "0.125", "94.5", "620"]),
      reason:
          "A value should keep three figures that say something and no "
          "zeros that say nothing",
    );
  });

  testWidgets("a line chart keeps a very long label along its scale on the "
      "page", (tester) async {
    final long = "W" * 1000;
    final words = await tester.wordsOf(
      ChartSlide.lines(
        id: "long",
        title: "Long",
        labels: [long, "2026"],
        series: const {
          "Sea": [1, 2],
        },
      ),
    );
    expect(
      tester.takeException(),
      isNull,
      reason: "A label that is far too long should not break the chart",
    );
    final label = words.firstWhere((word) => word.label == long).drawn;
    final scale = words.firstWhere((word) => word.label == "0").drawn;
    expect(
      const Rect.fromLTWH(0, 0, 1920, 1080).expandToInclude(label),
      equals(const Rect.fromLTWH(0, 0, 1920, 1080)),
      reason: "The label should be cut short within the page, at $label",
    );
    expect(
      label.top,
      greaterThan(scale.center.dy),
      reason:
          "The chart should leave the label its height below the lowest "
          "line of the scale, which is at ${scale.center.dy}",
    );
  });

  testWidgets("a chart without bars, labels or lines stays empty", (
    tester,
  ) async {
    final charts = [
      ChartSlide.bars(id: "bars", title: "No bars", values: const {}),
      ChartSlide.lines(
        id: "labels",
        title: "No labels",
        labels: const [],
        series: const {"Sea": []},
      ),
      ChartSlide.lines(
        id: "lines",
        title: "No lines",
        labels: const ["2025", "2026"],
        series: const {},
      ),
      ChartSlide.lines(
        id: "nothing",
        title: "Nothing",
        labels: const [],
        series: const {},
      ),
    ];
    for (final chart in charts) {
      await tester.present(chart);
      expect(
        tester.takeException(),
        isNull,
        reason: "The chart \"${chart.title}\" should draw without errors",
      );
    }
  });

  testWidgets("line names that end together stay beside the chart", (
    tester,
  ) async {
    for (final (edge, end) in [("lowest", 0), ("highest", 10)]) {
      final words = await tester.wordsOf(
        ChartSlide.lines(
          id: "tied",
          title: "Tied",
          labels: const ["Then", "Now"],
          series: {
            "Sea": [3, end],
            "Land": [5, end],
            "Ice": [7, end],
          },
        ),
      );
      Rect placeOf(String name) =>
          words.firstWhere((word) => word.label == name).drawn;
      final names = [
        for (final name in ["Sea", "Land", "Ice"]) placeOf(name),
      ]..sort((a, b) => a.top.compareTo(b.top));
      final scale = [
        for (final word in words)
          if (num.tryParse(word.label!) != null) word.drawn,
      ];
      final top = scale.map((mark) => mark.top).reduce(math.min);
      final bottom = placeOf("Then").top;
      expect(
        names.first.top,
        greaterThanOrEqualTo(top - 8),
        reason:
            "Three lines that end on the $edge line of the scale should "
            "keep their names below the top of the scale at $top",
      );
      expect(
        names.last.bottom,
        lessThanOrEqualTo(bottom),
        reason:
            "Three lines that end on the $edge line of the scale should "
            "keep their names above the labels along the bottom, which "
            "start at $bottom",
      );
      for (final (index, name) in names.indexed.skip(1)) {
        expect(
          name.top,
          greaterThanOrEqualTo(names[index - 1].bottom),
          reason:
              "The names of lines that end on the $edge line should stand "
              "under each other, not on each other",
        );
      }
    }
  });

  testWidgets("a card grid without items is empty", (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: CardGrid(
          items: const [],
          picture: (context, index, size) => const SizedBox(),
        ),
      ),
    );
    expect(
      tester.takeException(),
      isNull,
      reason: "A grid without items should lay out without errors",
    );
    expect(
      find.descendant(
        of: find.byType(CardGrid),
        matching: find.byType(Container),
      ),
      findsNothing,
      reason: "A grid without items should show no card",
    );
  });

  group("a line chart with a value missing", () {
    const days = ["Mon", "Tue", "Wed", "Thu", "Fri"];

    ChartSlide chartOf(Map<String, List<num?>> series) => ChartSlide.lines(
      id: "gap",
      title: "Gap",
      labels: days.sublist(0, series.values.first.length),
      series: series,
    );

    testWidgets("draws no line across the gap", (tester) async {
      final chart = await tester.shapesOf(
        chartOf({
          "Sea": [1, 2, null, 4, 5],
        }),
      );
      final gap = chart.across("Wed");
      expect(
        chart.strokes.where(
          (piece) =>
              math.min(piece.from.dx, piece.to.dx) < gap &&
              math.max(piece.from.dx, piece.to.dx) > gap,
        ),
        isEmpty,
        reason: "Nothing was measured on Wednesday, so no line may cross it",
      );
      expect(
        (
          chart.strokes.any((piece) => piece.to.dx < gap),
          chart.strokes.any((piece) => piece.from.dx > gap),
        ),
        (true, true),
        reason: "The line should run before the gap and go on after it",
      );
    });

    testWidgets("shows a value alone between two gaps as a dot", (
      tester,
    ) async {
      final chart = await tester.shapesOf(
        chartOf({
          "Sea": [1, null, 3, null, 5],
        }),
      );
      expect(
        chart.strokes,
        isEmpty,
        reason: "No two values follow each other, so there is no line to draw",
      );
      for (final day in ["Mon", "Wed", "Fri"]) {
        expect(
          chart.dots.where(
            (dot) => (dot.center.dx - chart.across(day)).abs() < 2,
          ),
          isNotEmpty,
          reason: "The value of $day stands alone and should show as a dot",
        );
      }
      for (final day in ["Tue", "Thu"]) {
        expect(
          chart.dots.where(
            (dot) => (dot.center.dx - chart.across(day)).abs() < 2,
          ),
          isEmpty,
          reason: "$day has no value, so nothing may be drawn there",
        );
      }
    });

    testWidgets("starts late, stops early and keeps its name at its last "
        "value", (tester) async {
      final chart = await tester.shapesOf(
        chartOf({
          "Sea": [null, 2, 4, null],
        }),
      );
      final reach = [
        for (final piece in chart.strokes) ...[piece.from.dx, piece.to.dx],
      ];
      expect(
        reach.reduce(math.min),
        closeTo(chart.across("Tue"), 2),
        reason: "The line should start at its first value, on Tuesday",
      );
      expect(
        reach.reduce(math.max),
        closeTo(chart.across("Wed"), 2),
        reason: "The line should stop at its last value, on Wednesday",
      );
      expect(
        chart.wordAt("Sea").center.dy,
        closeTo(chart.wordAt("4").center.dy, 12),
        reason:
            "The name should stand at the height of the last value, 4, and "
            "not at a zero for the day after",
      );
      expect(
        [for (final word in chart.words) word.label],
        isNot(contains(startsWith("-"))),
        reason: "A missing value is not a number and may not stretch the scale",
      );
    });

    testWidgets("leaves out a line without any value", (tester) async {
      final chart = await tester.shapesOf(
        chartOf({
          "Sea": [1, 2],
          "Land": [null, null],
        }),
      );
      expect(
        tester.takeException(),
        isNull,
        reason: "A line without values should not break the chart",
      );
      expect(
        [for (final word in chart.words) word.label],
        allOf(contains("Sea"), isNot(contains("Land"))),
        reason: "A line that is not there should have no name beside it",
      );

      final empty = await tester.shapesOf(
        chartOf({
          "Sea": [null, null],
        }),
      );
      expect(
        tester.takeException(),
        isNull,
        reason: "A chart whose only line has no values should still draw",
      );
      expect(
        [...empty.strokes, ...empty.dots],
        isEmpty,
        reason: "Without a value there is no line and no dot to draw",
      );
    });
  });
}

extension on List<Shape> {
  /// The words among these shapes.
  Iterable<Shape> get words =>
      where((shape) => shape.kind == ShapeKind.text && shape.label != null);

  /// Where the words that read [text] are drawn.
  Rect wordAt(String text) =>
      words.firstWhere((word) => word.label == text).drawn;

  /// How far across the page the point of a chart named [label] is.
  double across(String label) => wordAt(label).center.dx;

  /// What the chart itself painted among these shapes.
  Iterable<Shape> get charted =>
      where((shape) => shape.source == "_ChartPainter");

  /// The straight pieces of every line the chart stroked.
  List<LineEnds> get strokes => [
    for (final shape in charted)
      if (shape.kind == ShapeKind.path) ...?shape.line,
  ];

  /// Where the dots the chart painted are.
  List<Rect> get dots => [
    for (final shape in charted)
      if (shape.kind == ShapeKind.circle) shape.drawn,
  ];
}
