import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A full screen slide that fades in and counts how often its state is
/// created in [created].
class _CountingSlide extends Slide {
  _CountingSlide(this.index, this.created) : id = "counting_$index";

  @override
  final String id;

  final int index;
  final Map<int, int> created;

  @override
  Turn turn(AnimationRef ref) =>
      const Turn.fade(duration: Duration(milliseconds: 100));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {}

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: _Probe(
      label: "slide $index",
      onCreate: () => created[index] = (created[index] ?? 0) + 1,
    ),
  );
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onCreate, required this.label});

  final VoidCallback onCreate;
  final String label;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onCreate();
  }

  @override
  Widget build(BuildContext context) => Center(child: Text(widget.label));
}

extension on WidgetTester {
  Presentor get presentor =>
      widget<PresentationData>(find.byType(PresentationData)).presentor;

  Future<void> pumpDeck(List<Slide> slides, {int? initialSlide}) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: slides,
          initialSlide: initialSlide,
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    await pump();
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pump(16.ms);
    await pump(500.ms);
  }

  /// The slides whose label is in the tree, from back to front.
  List<String> get builtSlides => [
    for (final text in widgetList<Text>(find.textContaining("slide ")))
      text.data!,
  ];
}

List<Slide> _deck(int count, Map<int, int> created) => [
  for (var index = 0; index < count; index++) _CountingSlide(index, created),
];

void main() {
  testWidgets("only the shown slide is built once it has entered", (
    tester,
  ) async {
    await tester.pumpDeck(_deck(5, {}));
    for (var press = 0; press < 4; press++) {
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
    }

    expect(tester.presentor.currentSlideIndex, 4);
    expect(tester.builtSlides, [
      "slide 4",
    ], reason: "A page that the shown slide covers should have left the stage");
  });

  testWidgets("the slide beneath shows through while the next one enters", (
    tester,
  ) async {
    await tester.pumpDeck(_deck(3, {}));
    await tester.pressKey(LogicalKeyboardKey.arrowRight);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(16.ms);
    await tester.pump(50.ms);

    expect(tester.builtSlides, ["slide 1", "slide 2"]);
    final presentor = tester.presentor;
    expect(
      presentor.signals.read(presentor.playthrough.pages[2].presence),
      inExclusiveRange(0, 1),
      reason: "The entering slide should be partly see through",
    );
  });

  testWidgets("starting on a later slide builds no earlier slides", (
    tester,
  ) async {
    await tester.pumpDeck(_deck(6, {}), initialSlide: 5);

    expect(tester.builtSlides, ["slide 5"]);
  });

  testWidgets("going back builds the slide that is now shown", (tester) async {
    await tester.pumpDeck(_deck(4, {}), initialSlide: 3);

    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    expect(tester.builtSlides, ["slide 2"]);

    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    expect(tester.builtSlides, ["slide 1"]);
  });

  testWidgets("a page keeps its state while it stays on stage", (tester) async {
    final created = <int, int>{};
    await tester.pumpDeck(_deck(3, created));

    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    expect(created, {
      0: 1,
      1: 1,
    }, reason: "The first slide should keep its state while the next enters");

    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    expect(created, {
      0: 2,
      1: 1,
    }, reason: "A page that left the stage is built again when it comes back");
  });

  testWidgets("an actor that stays is seen over the page of a later slide", (
    tester,
  ) async {
    final badge = BoxActor(
      "badge",
      const Place.rect(Rect.fromLTWH(10, 10, 100, 100)),
      (context) =>
          const ColoredBox(key: ValueKey("badge"), color: Color(0xFFFF0000)),
    );

    await tester.pumpDeck([_Enters(badge), _CountingSlide(1, {})]);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);

    expect(tester.presentor.currentSlideIndex, 1);
    expect(
      find.byKey(const ValueKey("badge")).hitTestable(),
      findsOneWidget,
      reason: "The page of the new slide should come in beneath the actor",
    );
  });

  testWidgets("an actor draws text with the style a page gives it", (
    tester,
  ) async {
    final label = BoxActor(
      "label",
      const Place.rect(Rect.fromLTWH(10, 10, 300, 100)),
      (context) => const Text("on stage"),
    );

    await tester.pumpDeck([_Enters(label), _CountingSlide(1, {})]);

    TextStyle styleOf(String text) => tester
        .widget<RichText>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        )
        .text
        .style!;

    await tester.pressKey(LogicalKeyboardKey.arrowRight);

    expect(
      styleOf("on stage").decoration,
      styleOf("slide 1").decoration,
      reason:
          "Text of an actor should not get the underline of text outside "
          "a material surface",
    );
    expect(styleOf("on stage").fontSize, styleOf("slide 1").fontSize);
  });

  testWidgets("actors move and leave beside the turn of a page", (
    tester,
  ) async {
    final stays = BoxActor(
      "stays",
      const Place.rect(Rect.fromLTWH(10, 10, 100, 100)),
      (context) => const SizedBox(key: ValueKey("stays")),
    );
    final leaves = BoxActor(
      "leaves",
      const Place.rect(Rect.fromLTWH(200, 10, 100, 100)),
      (context) => const SizedBox(key: ValueKey("leaves")),
    );
    const corner = Place.rect(Rect.fromLTWH(500, 300, 50, 50));

    await tester.pumpDeck([
      _Script((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref.all([
            stays.fadeIn(duration: Duration.zero),
            leaves.fadeIn(duration: Duration.zero),
          ]);
        });
      }),
      _Script(
        (ref) sync* {
          yield* ref.stage("one", (ref) sync* {});
        },
        id: "turn",
        turn: (ref) => Turn.slide(
          duration: 100.ms,
          beside: [
            stays.to(corner, 100.ms),
            leaves.leave(duration: 100.ms),
          ],
        ),
      ),
    ]);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);

    final signals = tester.presentor.signals;
    expect(tester.presentor.currentSlideIndex, 1);
    expect(signals.read(stays.place), corner);
    expect(signals.read(Cast.onStage).contains(stays), isTrue);
    expect(
      signals.read(Cast.onStage).contains(leaves),
      isFalse,
      reason: "An actor that leaves beside the turn should be gone after it",
    );
    expect(
      signals.read(Cast.onStage).pages,
      hasLength(1),
      reason: "The page before should be off stage once the turn has played",
    );
  });
}

/// A slide with a page that plays [script].
class _Script extends Slide {
  _Script(
    this.script, {
    this.id = "_Script",
    Turn Function(AnimationRef ref)? turn,
  }) : _turn = turn;

  @override
  final String id;

  final AnimationGenerator script;
  final Turn Function(AnimationRef ref)? _turn;

  @override
  Turn turn(AnimationRef ref) => _turn?.call(ref) ?? const Turn.cut();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

/// A slide that brings [actor] on stage and never takes it off.
class _Enters extends Slide {
  _Enters(this.actor);

  @override
  String get id => "_Enters";

  final Actor actor;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(actor.fadeIn(duration: Duration.zero));
    });
  }
}
