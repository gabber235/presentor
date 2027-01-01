import "dart:ui" as ui;

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/deck_list.dart";
import "package:presentor_launcher/src/deck_stage.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/opening/stored_picture.dart";
import "package:presentor_launcher/src/slide_thumbnail.dart";

import "sample_slides.dart";

final _label = Signal.constant("arrived", debugLabel: "staged label");

/// Shows "built" after its first stage and "gone" in its exit animation.
class _StagedSlide extends Slide {
  const _StagedSlide();

  @override
  String get id => "_StagedSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledText(_label));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {
      yield _label.set("built");
    });
    yield _label.set("gone");
  }
}

const _first = Deck(title: "First lesson", slides: [TextSlide("one")]);
const _second = Deck(
  title: "Second lesson",
  slides: [TextSlide("two"), TextSlide("two b")],
);
const _routers = Deck(
  title: "Routers",
  group: "Computer Networks",
  slides: [TextSlide("routers")],
);
const _switches = Deck(
  title: "Switches",
  group: "Computer Networks",
  slides: [TextSlide("switches")],
);
const _news = Deck(
  title: "January news",
  group: "Tech News",
  slides: [TextSlide("news")],
);
const _decks = [_first, _second, _routers, _switches, _news];

/// A deck whose second slide has two stages.
const _staged = Deck(
  title: "Staged lesson",
  slides: [TextSlide("intro"), _StagedSlide()],
);

extension on ui.Image {
  /// The raw pixels, to compare two stills.
  Future<List<int>> get pixels async =>
      (await toByteData())!.buffer.asUint8List();
}

extension on WidgetTester {
  Future<void> pumpLauncher({List<Deck> decks = _decks}) async {
    view.physicalSize = const Size(1440, 900);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      LauncherApp(talks: {for (final deck in decks) deck.title: deck}),
    );
    await pump();
  }

  /// Shows one [SlideThumbnail] and returns the stills it fills.
  Future<SlideStills> pumpThumbnail(
    Deck deck, {
    int slide = 0,
    int? stage,
    bool live = false,
  }) async {
    final stills = SlideStills();
    addTearDown(stills.dispose);
    await pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            child: SlideThumbnail(
              deck: deck,
              slide: slide,
              stage: stage,
              live: live,
              stills: stills,
            ),
          ),
        ),
      ),
    );
    return stills;
  }

  /// Where the presented deck is, if a deck is presented.
  PresentationPosition get presentedPosition => widget<PresentationData>(
    find.byType(PresentationData).last,
  ).presentor.position.value;

  /// The labels of the stage row.
  Iterable<String?> get stageLabels => widgetList<Text>(
    find.descendant(of: find.byType(StageStrip), matching: find.byType(Text)),
  ).map((text) => text.data);

  /// Lets the slide thumbnails settle so no capture timer outlives the test.
  Future<void> settleThumbnails() => pump(const Duration(seconds: 3));

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pump(const Duration(milliseconds: 200));
  }

  Future<void> pressControlF() async {
    await sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await pressKey(LogicalKeyboardKey.keyF);
    await sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  }

  /// The slides of the deck that is being presented, if any.
  List<Slide>? get presentedSlides {
    final presentation = find.byType(Presentation);
    if (presentation.evaluate().isEmpty) return null;
    return widget<Presentation>(presentation).slides;
  }

  /// The deck, slide and stage shown in the big preview.
  DeckSelection get previewed {
    final preview = widget<SlideThumbnail>(
      find.byWidgetPredicate(
        (widget) => widget is SlideThumbnail && widget.live,
      ),
    );
    return DeckSelection(
      preview.deck,
      slide: preview.slide,
      stage: preview.stage,
    );
  }

  Iterable<String> get listedDecks =>
      widgetList<DeckRow>(find.byType(DeckRow)).map((row) => row.deck.title);

  bool get searchFocused =>
      widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
}

/// The row of the deck called [title] in the picker. Finding it by its text
/// would also match the footers of its slide thumbnails.
Finder _rowOf(String title) => find.byWidgetPredicate(
  (widget) => widget is DeckRow && widget.deck.title == title,
);

void main() {
  testWidgets("the picker survives a one pixel startup frame", (tester) async {
    tester.view
      ..physicalSize = const Size(1, 1)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const LauncherApp(talks: {"First lesson": _first}));
    expect(
      tester.takeException(),
      isNull,
      reason: "The platform has yet to size the window",
    );
    tester.view.physicalSize = const Size(320, 180);
    await tester.pump();
    expect(
      tester.takeException(),
      isNull,
      reason: "Intermediate window sizes also need to fit",
    );
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pump();
    expect(
      find.text("Start"),
      findsOneWidget,
      reason: "The picker appears as soon as the window opens",
    );
  });

  group("picker", () {
    testWidgets("start is reachable with large text in a small window", (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpLauncher();
      tester.view.physicalSize = const Size(760, 540);
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason: "The preview and controls should fit independently",
      );
      await tester.tap(find.text("Start presentation"));
      await tester.pump();
      expect(
        tester.presentedSlides,
        _first.slides,
        reason: "Start should launch the selected deck",
      );
    });

    testWidgets("cancelling an empty search restores the original position", (
      tester,
    ) async {
      await tester.pumpLauncher();
      await tester.tap(_rowOf("Second lesson"));
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressControlF();
      await tester.enterText(find.byType(EditableText), "First");
      await tester.pump();
      await tester.enterText(find.byType(EditableText), "Firstzzz");
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(
        tester.previewed,
        const DeckSelection(_second, slide: 1),
        reason:
            "Escape should return to the same slide even when intermediate results selected another deck",
      );
      await tester.settleThumbnails();
    });

    testWidgets("opens a clicked deck and returns on escape", (tester) async {
      await tester.pumpLauncher();

      await tester.tap(_rowOf("Second lesson"));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester.previewed,
        const DeckSelection(_second),
        reason: "Clicking a deck should show it on the stage",
      );

      await tester.tap(_rowOf("Second lesson"));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester.presentedSlides,
        same(_second.slides),
        reason: "Clicking the selected deck again should present it",
      );

      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(
        tester.presentedSlides,
        isNull,
        reason: "Escape should close the deck",
      );
      expect(
        find.byType(DeckRow),
        findsWidgets,
        reason: "Escape should return to the picker",
      );
      await tester.settleThumbnails();
    });

    for (final (next, start) in [
      (LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.enter),
      (LogicalKeyboardKey.pageDown, LogicalKeyboardKey.f5),
    ]) {
      testWidgets(
        "moves with ${next.keyLabel} and starts with ${start.keyLabel}",
        (tester) async {
          await tester.pumpLauncher();

          await tester.pressKey(next);
          await tester.pressKey(start);

          expect(
            tester.presentedSlides,
            same(_second.slides),
            reason:
                "${next.keyLabel} should select the second deck and "
                "${start.keyLabel} should start it",
          );
        },
      );
    }

    testWidgets("fades a hovered row through white only", (tester) async {
      await tester.pumpLauncher();
      final row = _rowOf("Second lesson");
      final background = find.descendant(
        of: find.descendant(of: row, matching: find.byType(AnimatedContainer)),
        matching: find.byType(DecoratedBox),
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(row));
      for (var frame = 0; frame <= 8; frame++) {
        final decoration =
            tester.widget<DecoratedBox>(background.first).decoration
                as BoxDecoration;
        final color = decoration.color!;
        expect(
          [color.r, color.g, color.b],
          [1, 1, 1],
          reason:
              "The hover fill should only change its opacity, frame $frame "
              "was $color",
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.settleThumbnails();
    });

    testWidgets("page down skips group headers", (tester) async {
      await tester.pumpLauncher();

      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pressKey(LogicalKeyboardKey.pageDown);

      expect(
        tester.previewed.deck,
        _routers,
        reason: "A clicker should step from deck to deck",
      );
      await tester.settleThumbnails();
    });
  });

  group("search", () {
    testWidgets("filters by title, subtitle and group", (tester) async {
      await tester.pumpLauncher();

      await tester.enterText(find.byType(TextField), "rout");
      await tester.pump();
      expect(tester.listedDecks, [
        "Routers",
      ], reason: "Only decks with a matching title should be listed");
      expect(
        find.widgetWithText(DeckGroupHeader, "Computer Networks"),
        findsOneWidget,
        reason: "A match should still show its group",
      );

      await tester.enterText(find.byType(TextField), "networks");
      await tester.pump();
      expect(tester.listedDecks, [
        "Routers",
        "Switches",
      ], reason: "Searching a group name should list the decks in it");
      await tester.settleThumbnails();
    });

    testWidgets("keeps the stage on a deck it still lists", (tester) async {
      await tester.pumpLauncher();
      expect(
        tester.previewed.deck,
        _first,
        reason: "The first deck should start on the stage",
      );

      await tester.enterText(find.byType(TextField), "rout");
      await tester.pump();
      expect(
        tester.previewed.deck,
        _routers,
        reason: "A filtered out deck should give the stage to the first result",
      );

      await tester.enterText(find.byType(TextField), "zzz");
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SlideThumbnail && widget.live,
        ),
        findsNothing,
        reason: "Without results the stage should not preview a hidden deck",
      );
      expect(
        find.text("No deck to preview"),
        findsOneWidget,
        reason: "Without results the stage should say there is nothing to show",
      );

      await tester.pressKey(LogicalKeyboardKey.enter);
      await tester.pressKey(LogicalKeyboardKey.enter);
      expect(
        tester.presentedSlides,
        isNull,
        reason: "Enter should not start a deck the search hides",
      );
      await tester.settleThumbnails();
    });

    testWidgets("explains what to do when nothing matches", (tester) async {
      await tester.pumpLauncher();

      await tester.enterText(find.byType(TextField), "zzz");
      await tester.pump();

      expect(
        find.text("No decks match \"zzz\""),
        findsOneWidget,
        reason: "An empty result should say that nothing matched",
      );
      expect(
        find.textContaining("Press Esc to clear the search"),
        findsOneWidget,
        reason: "An empty result should say how to get the decks back",
      );
      await tester.settleThumbnails();
    });

    testWidgets("is focused with slash", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.slash);

      expect(
        tester.searchFocused,
        isTrue,
        reason: "Slash should move the keyboard into the search field",
      );
      await tester.settleThumbnails();
    });

    testWidgets("is focused with control F", (tester) async {
      await tester.pumpLauncher();
      await tester.pressControlF();

      expect(
        tester.searchFocused,
        isTrue,
        reason: "Control F should move the keyboard into the search field",
      );
      await tester.settleThumbnails();
    });

    testWidgets("hands the keyboard back to the list", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.slash);
      await tester.enterText(find.byType(TextField), "switch");
      await tester.pump();

      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(
        tester.previewed.deck,
        _switches,
        reason: "Down from the search field should select the first result",
      );
      expect(
        tester.searchFocused,
        isFalse,
        reason: "Down from the search field should move into the results",
      );

      await tester.pressKey(LogicalKeyboardKey.slash);
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
        reason: "Escape should clear the search",
      );
      expect(
        tester.listedDecks,
        hasLength(_decks.length),
        reason: "Clearing the search should list every deck again",
      );
      await tester.pressKey(LogicalKeyboardKey.enter);
      expect(
        tester.presentedSlides,
        same(_switches.slides),
        reason: "After Escape the keyboard should be back in the list",
      );
    });
  });

  group("groups", () {
    testWidgets("collapse and expand from the keyboard", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      expect(
        tester.previewed.deck,
        _routers,
        reason: "The cursor should be on the first deck of the group",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        tester.listedDecks,
        isNot(contains("Routers")),
        reason: "Left on a deck and then on its header should collapse it",
      );
      expect(
        find.text("2 decks"),
        findsOneWidget,
        reason: "A collapsed group should still say how many decks it has",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(
        tester.listedDecks,
        contains("Routers"),
        reason: "Right on a collapsed header should expand it",
      );
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(
        tester.previewed.deck,
        _routers,
        reason: "Right on an open header should move to its first deck",
      );
      await tester.settleThumbnails();
    });

    testWidgets("collapse when their header is clicked", (tester) async {
      await tester.pumpLauncher();

      await tester.tap(find.widgetWithText(DeckGroupHeader, "Tech News"));
      await tester.pump();

      expect(
        tester.listedDecks,
        isNot(contains("January news")),
        reason: "Clicking a header should collapse its group",
      );
      expect(
        tester.listedDecks,
        contains("Routers"),
        reason: "Other groups should stay open",
      );
      await tester.settleThumbnails();
    });

    test("list ungrouped decks first and groups in order", () {
      final listing = _decks.listing(collapsed: {"Tech News"});

      expect(
        [
          for (final entry in listing)
            switch (entry) {
              GroupEntry(:final name, :final expanded) =>
                "$name ${expanded ? "open" : "closed"}",
              DeckEntry(:final deck) => deck.title,
            },
        ],
        [
          "First lesson",
          "Second lesson",
          "Computer Networks open",
          "Routers",
          "Switches",
          "Tech News closed",
        ],
        reason: "Groups should follow the ungrouped decks and hide when closed",
      );
    });
  });

  group("filmstrip", () {
    testWidgets("shows a numbered thumbnail of every slide", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.arrowDown);

      final numbers = find.descendant(
        of: find.byType(Filmstrip),
        matching: find.byType(Text),
      );
      expect(
        tester.widgetList<Text>(numbers).map((text) => text.data),
        containsAllInOrder(["1", "2"]),
        reason: "The filmstrip should number every slide of the deck",
      );
      await tester.settleThumbnails();
    });

    testWidgets("previews the clicked slide", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.arrowDown);

      await tester.tap(
        find.descendant(of: find.byType(Filmstrip), matching: find.text("2")),
      );
      await tester.pump();

      expect(
        tester.previewed,
        const DeckSelection(_second, slide: 1),
        reason: "Clicking a slide should show it in the big preview",
      );
      expect(
        find.textContaining("Slide 2 of 2"),
        findsOneWidget,
        reason: "The details should say which slide is shown",
      );
      await tester.settleThumbnails();
    });

    testWidgets("is walked with the arrow keys", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.arrowDown);

      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(
        tester.previewed,
        const DeckSelection(_second, slide: 1),
        reason: "Right on a deck should enter the filmstrip and pick a slide",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowUp);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      expect(
        tester.previewed.deck,
        _routers,
        reason: "Up should return the keyboard to the deck list",
      );
      await tester.settleThumbnails();
    });

    testWidgets("pages into the next and previous deck", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);

      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      expect(
        tester.previewed,
        const DeckSelection(_routers),
        reason: "Page down on the last slide should open the next deck",
      );

      await tester.pressKey(LogicalKeyboardKey.pageUp);
      expect(
        tester.previewed,
        const DeckSelection(_second, slide: 1),
        reason:
            "Page up on the first slide should open the previous deck "
            "at its last slide",
      );

      await tester.pressKey(LogicalKeyboardKey.pageUp);
      await tester.pressKey(LogicalKeyboardKey.pageUp);
      await tester.pressKey(LogicalKeyboardKey.pageUp);
      expect(
        tester.previewed,
        const DeckSelection(_first),
        reason: "Page up on the first slide of the first deck should stay",
      );

      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      expect(
        tester.previewed,
        const DeckSelection(_second, slide: 1),
        reason: "The filmstrip should keep the keyboard after changing deck",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(
        tester.previewed,
        const DeckSelection(_second, slide: 1),
        reason: "Right on the last slide should not leave the deck",
      );
      await tester.settleThumbnails();
    });

    testWidgets("starts the deck at the picked slide", (tester) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);

      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        tester.presentedSlides,
        same(_second.slides),
        reason: "Enter in the filmstrip should start the deck",
      );
      expect(
        tester.presentedPosition,
        const PresentationPosition(1),
        reason: "The deck should start at the beginning of the picked slide",
      );
    });

    testWidgets("returns to the picker on escape after a late start", (
      tester,
    ) async {
      await tester.pumpLauncher();
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.enter);

      await tester.pressKey(LogicalKeyboardKey.escape);

      expect(
        tester.presentedSlides,
        isNull,
        reason: "Escape should leave a deck that started at a later slide",
      );
      await tester.settleThumbnails();
    });
  });

  group("stage row", () {
    /// Opens [_staged] on its staged slide and waits until the preview knows
    /// its stages.
    Future<void> pickStagedSlide(WidgetTester tester) async {
      await tester.pumpLauncher(decks: [_staged]);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump();
    }

    testWidgets("is explained in the key hints", (tester) async {
      await tester.pumpLauncher();

      expect(
        find.text("Stages"),
        findsOneWidget,
        reason: "The key hints should say that down leads to the stages",
      );
      await tester.settleThumbnails();
    });

    testWidgets("shows a still of every stage of the picked slide", (
      tester,
    ) async {
      await pickStagedSlide(tester);

      expect(tester.stageLabels, [
        "Stage 1",
        "Stage 2",
      ], reason: "The stage row should list both stages of the slide");
      await tester.settleThumbnails();
    });

    testWidgets("is walked with down, left, right and up", (tester) async {
      await pickStagedSlide(tester);

      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      expect(
        tester.previewed,
        const DeckSelection(_staged, slide: 1, stage: 0),
        reason: "Down in the filmstrip should pick the first stage",
      );
      expect(
        find.textContaining("Slide 2 of 2, stage 1 of 2"),
        findsOneWidget,
        reason: "The details should say which stage is shown",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(
        tester.previewed,
        const DeckSelection(_staged, slide: 1, stage: 1),
        reason: "Right should stop at the last stage",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        tester.previewed.stage,
        0,
        reason: "Left should pick the previous stage",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowUp);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        tester.previewed,
        const DeckSelection(_staged),
        reason:
            "Up should return to the filmstrip, where a new slide has no "
            "stage picked",
      );
      await tester.settleThumbnails();
    });

    testWidgets("previews the picked stage", (tester) async {
      await pickStagedSlide(tester);
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.settleThumbnails();
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump();
      }

      expect(
        find.text("arrived"),
        findsOneWidget,
        reason: "The preview should show the slide at its first stage",
      );
      await tester.settleThumbnails();
    });

    testWidgets("starts the deck at the picked stage", (tester) async {
      await pickStagedSlide(tester);
      await tester.pressKey(LogicalKeyboardKey.arrowDown);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);

      await tester.pressKey(LogicalKeyboardKey.enter);

      expect(
        tester.presentedPosition,
        const PresentationPosition(1, 1),
        reason: "Enter in the stage row should start at the picked stage",
      );
      expect(
        find.text("built"),
        findsOneWidget,
        reason: "The presentation should show the slide at that stage",
      );
    });
  });

  group("deck details", () {
    test("come from the splash screen and the slides", () {
      const deck = Deck(
        title: "Networks",
        slides: [
          SplashScreenSlide(
            id: "SplashScreenSlide",
            title: "Networks",
            subtitle: "Computer Networks",
          ),
          TextSlide("one"),
        ],
      );

      expect(
        deck.subtitle,
        "Computer Networks",
        reason: "The subtitle should come from the opening splash screen",
      );
      expect(
        deck.slideCountLabel,
        "2 slides",
        reason: "The slide count should count every slide",
      );
    });

    test("leave out what the deck does not have", () {
      expect(
        _first.subtitle,
        isNull,
        reason: "A deck without a splash screen has no subtitle",
      );
      expect(
        _first.slideCountLabel,
        "1 slide",
        reason: "A single slide should not be pluralized",
      );
    });
  });

  group("slide thumbnail", () {
    testWidgets("renders the requested slide", (tester) async {
      await tester.pumpThumbnail(_second, slide: 1);

      expect(
        find.text("two b"),
        findsOneWidget,
        reason: "The thumbnail should show the requested slide",
      );
      expect(
        find.text("two"),
        findsNothing,
        reason: "The thumbnail should only build that slide",
      );
      await tester.settleThumbnails();
    });

    testWidgets("shows the slide at its last stage", (tester) async {
      await tester.pumpThumbnail(
        const Deck(title: "Staged", slides: [_StagedSlide()]),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.text("built"),
        findsOneWidget,
        reason: "A thumbnail should show every build but not the exit",
      );
      await tester.settleThumbnails();
    });

    testWidgets("waits to capture a slide until it has been painted", (
      tester,
    ) async {
      final stills = SlideStills();
      addTearDown(stills.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ListView(
            controller: scroll,
            children: [
              const SizedBox(height: 700),
              SizedBox(
                width: 320,
                child: SlideThumbnail(deck: _second, stills: stills),
              ),
            ],
          ),
        ),
      );

      await tester.pump(const Duration(seconds: 3));
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        tester.takeException(),
        isNull,
        reason: "A thumbnail laid out but not painted should not capture yet",
      );

      scroll.jumpTo(400);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(
        tester.takeException(),
        isNull,
        reason: "A thumbnail scrolled into view should capture cleanly",
      );
    });

    testWidgets("shows a cover while a drawing waits for the talk to open", (
      tester,
    ) async {
      const deck = Deck(title: "Heavy deck", slides: [_HeavySlide()]);
      await tester.pumpLauncher(decks: const [deck, _second]);
      await tester.pump();
      await tester.settleThumbnails();
      // The row, the stage and the filmstrip each build the slide in turn.
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(16.ms);
      }
      expect(_HeavySlide.starts, 0, reason: "Nobody opened the talk");
      expect(
        find.byType(_Heavy),
        findsNothing,
        reason: "The cover takes the place of the slide",
      );
      expect(
        tester.stageLabels,
        hasLength(2),
        reason: "The stages can be picked all the same",
      );

      await tester.pressKey(LogicalKeyboardKey.enter);
      await tester.pump(1.seconds);
      expect(
        _HeavySlide.starts,
        greaterThan(0),
        reason: "The talk is open now",
      );
      await tester.settleThumbnails();
    });

    testWidgets("its cover is the picture the talk opened with", (
      tester,
    ) async {
      final deck = Deck(
        title: "Heavy deck",
        slides: [const _HeavySlide(), const _HeavySlide().withId("more")],
      );
      final opening = await tester.runAsync(_Opened.make);
      for (final (slide, pictures) in [(0, 1), (1, 0)]) {
        final stills = SlideStills(openings: {deck: opening!});
        addTearDown(stills.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: DrawingFor(
              DrawnFor.glance,
              child: SlideThumbnail(
                key: ValueKey(slide),
                deck: deck,
                slide: slide,
                stills: stills,
              ),
            ),
          ),
        );
        await tester.settleThumbnails();
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(16.ms);
        }
        expect(
          find.byType(Image),
          findsNWidgets(pictures),
          reason: "Only the first slide opens the talk",
        );
        expect(
          find.text("Heavy deck"),
          findsNWidgets(1 - pictures),
          reason: "The title is for where there is no picture",
        );
      }
    });

    testWidgets("shows the slide at a given stage", (tester) async {
      await tester.pumpThumbnail(_staged, slide: 1, stage: 0, live: true);
      await tester.pump();
      await tester.pump();

      expect(
        find.text("arrived"),
        findsOneWidget,
        reason: "A thumbnail of the first stage should show that stage",
      );
      await tester.settleThumbnails();
    });

    testWidgets("captures a still of every stage when live", (tester) async {
      const deck = Deck(title: "Three stages", slides: [ThreeStageSlide()]);
      final stills = await tester.pumpThumbnail(deck, live: true);
      await tester.pump();
      await tester.pump();
      await tester.settleThumbnails();
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump();
      }

      expect(
        stills.stageCount((deck, 0)),
        3,
        reason: "Settling the slide should count its stages",
      );
      expect(
        [
          for (final stage in [0, 1, 2, null]) stills[(deck, 0, stage)],
        ],
        everyElement(isNotNull),
        reason: "The live thumbnail should capture every stage once",
      );
      expect(
        stills[(deck, 0, 2)],
        same(stills[(deck, 0, null)]),
        reason: "The last stage should share the still of the whole slide",
      );
      final pixels = await tester.runAsync(
        () => Future.wait([
          for (final stage in [0, 1, 2]) stills[(deck, 0, stage)]!.pixels,
        ]),
      );
      for (final (a, b) in [(0, 1), (1, 2), (0, 2)]) {
        expect(
          pixels![a],
          isNot(pixels[b]),
          reason:
              "Stage ${a + 1} and ${b + 1} should differ: each stage must be "
              "captured after it was painted, not while the slide still "
              "showed an earlier state",
        );
      }
    });

    testWidgets("falls back to the title when the slide cannot build", (
      tester,
    ) async {
      await tester.pumpThumbnail(
        const Deck(title: "Broken deck", slides: [BrokenSlide()]),
      );

      expect(
        tester.takeException(),
        isNull,
        reason: "A slide that fails to build should not break the picker",
      );
      expect(
        find
            .text("Broken deck")
            .evaluate()
            .where(
              (text) =>
                  text.findAncestorWidgetOfExactType<SlideFooter>() == null,
            ),
        hasLength(1),
        reason: "The thumbnail should fall back to a cover with the title",
      );
      await tester.settleThumbnails();
    });
  });
}

/// The picture of a talk that opened before its code changed.
class _Opened extends StoredPicture {
  _Opened(this.bytes) : super("now");

  static Future<_Opened> make() async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
    final image = await recorder.endRecording().toImage(8, 8);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return _Opened(
      KeptPicture(
        stamp: "then",
        look: "front",
        png: Uint8List.sublistView(png!),
      ).toBytes(),
    );
  }

  final Uint8List bytes;

  @override
  bool get keeps => true;

  @override
  Future<bool> get isAsBuilt async => true;

  @override
  Future<Uint8List?> read() async => bytes;

  @override
  Future<void> write(Uint8List bytes) async {}
}

/// A drawing that starts something costly when it first shows, except for a
/// list of talks.
class _Heavy extends LeafRenderObjectWidget {
  const _Heavy();

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeavy(DrawnFor.of(context));
}

class _RenderHeavy extends RenderBox implements GettingReady {
  _RenderHeavy(this._use);

  final DrawnFor _use;

  @override
  bool get isReady => true;

  @override
  String get waitsFor => "nothing";

  @override
  int get stepsLeft => 0;

  @override
  Object? get error => _use == DrawnFor.glance ? "It is left out." : null;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_use != DrawnFor.glance) _HeavySlide.starts++;
  }
}

class _HeavySlide extends Slide {
  const _HeavySlide();

  static int starts = 0;

  @override
  String get id => "heavy";

  @override
  Widget build(BuildContext context) => const _Heavy();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }
}
