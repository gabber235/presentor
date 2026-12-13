import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _TextSlide extends Slide {
  const _TextSlide(this.text) : id = text;

  @override
  final String id;

  final String text;

  @override
  Widget build(BuildContext context) => Center(child: Text(text));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

final _stage = Signal.constant(-1, debugLabel: "stage");

/// Shows which of its two stages it is at.
class _StagedSlide extends Slide {
  const _StagedSlide();

  @override
  String get id => "_StagedSlide";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text("stage ${ref.watch(_stage)}"),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      ref.set(_stage, 0);
    });
    yield* ref.stage("two", (ref) sync* {
      ref.set(_stage, 1);
    });
  }
}

class _Marker extends InheritedWidget {
  const _Marker({required super.child});

  @override
  bool updateShouldNotify(_Marker oldWidget) => false;
}

void main() {
  testWidgets("shows the first slide with the title and theme", (tester) async {
    final theme = buildTheme(Brightness.dark);
    await tester.pumpWidget(
      DeckApp(
        deck: Deck(
          title: "Talk",
          theme: theme,
          slides: const [_TextSlide("first"), _TextSlide("second")],
        ),
      ),
    );
    await tester.pump(16.ms);

    expect(
      find.text("first"),
      findsOneWidget,
      reason: "A deck should start on its first slide",
    );
    expect(
      find.text("second"),
      findsNothing,
      reason: "Later slides should not be built before they are reached",
    );
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.title,
      "Talk",
      reason: "The app title should come from the deck",
    );
    expect(
      app.theme,
      same(theme),
      reason: "The app should use the theme of the deck",
    );
  });

  test("defaults to the light theme", () {
    const deck = Deck(title: "Talk", slides: []);
    expect(
      deck.effectiveTheme.brightness,
      Brightness.light,
      reason: "A deck without a theme should use buildTheme(Brightness.light)",
    );
  });

  testWidgets("passes the design size to the presentation", (tester) async {
    await tester.pumpWidget(
      const DeckApp(
        deck: Deck(
          title: "Talk",
          designSize: Size(1920, 1080),
          slides: [_TextSlide("first")],
        ),
      ),
    );

    final presentation = tester.widget<Presentation>(find.byType(Presentation));
    expect(
      presentation.designSize,
      const Size(1920, 1080),
      reason: "The deck should lay its slides out on its design canvas",
    );
  });

  testWidgets("wraps the presentation with the builder", (tester) async {
    await tester.pumpWidget(
      DeckApp(
        deck: Deck(
          title: "Talk",
          slides: const [_TextSlide("first")],
          builder: (context, presentation) => _Marker(child: presentation),
        ),
      ),
    );
    // The first tick turns the first page in.
    await tester.pump();

    expect(
      find.ancestor(
        of: find.byType(Presentation),
        matching: find.byType(_Marker),
      ),
      findsOneWidget,
      reason: "The builder should sit above the presentation",
    );
    expect(
      find.text("first"),
      findsOneWidget,
      reason: "The wrapped presentation should still show the slides",
    );
  });

  testWidgets("starts at the given slide and stage", (tester) async {
    const deck = Deck(
      title: "Talk",
      slides: [_TextSlide("first"), _StagedSlide()],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) =>
              deck.build(context, start: const PresentationPosition(1, 1)),
        ),
      ),
    );
    await tester.pump(16.ms);

    expect(
      find.text("stage 1"),
      findsOneWidget,
      reason: "The deck should open on the second stage of the second slide",
    );
    expect(
      tester
          .widget<PresentationData>(find.byType(PresentationData))
          .presentor
          .position
          .value,
      const PresentationPosition(1, 1),
      reason: "The presentor should report the start position",
    );
  });

  testWidgets("builds one slide at a stage in its own theme and size", (
    tester,
  ) async {
    final theme = buildTheme(Brightness.dark);
    final deck = Deck(
      title: "Talk",
      theme: theme,
      designSize: const Size(1280, 720),
      slides: const [_TextSlide("first"), _StagedSlide()],
      builder: (context, slide) => _Marker(child: slide),
    );
    final settles = <int?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: FittedBox(
            child: Builder(
              builder: (context) =>
                  deck.buildSlide(context, 1, stage: 1, onSettled: settles.add),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.text("stage 1"),
      findsOneWidget,
      reason: "The slide should be shown at the requested stage",
    );
    expect(settles, [2], reason: "The slide should settle once");
    expect(
      tester.getSize(find.byType(SlideAtStage)),
      const Size(1280, 720),
      reason: "The slide should be laid out at the design size of the deck",
    );
    final context = tester.element(find.text("stage 1"));
    expect(
      MediaQuery.sizeOf(context),
      const Size(1280, 720),
      reason: "The slide should measure the screen as its canvas",
    );
    expect(
      Theme.of(context).colorScheme.surface,
      theme.colorScheme.surface,
      reason: "The slide should be shown in the theme of the deck",
    );
    expect(
      find.ancestor(
        of: find.byType(SlideAtStage),
        matching: find.byType(_Marker),
      ),
      findsOneWidget,
      reason: "The builder of the deck should wrap the slide too",
    );
  });

  test("lays slides out at 1920 by 1080 without a design size", () {
    const deck = Deck(title: "Talk", slides: []);
    expect(
      deck.canvasSize,
      const Size(1920, 1080),
      reason: "A deck without a design size should use a full HD canvas",
    );
  });
}
