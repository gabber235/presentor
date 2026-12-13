import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _Slide extends Slide {
  const _Slide({this.id = "_Slide", this.footer = true});

  @override
  final String id;

  final bool footer;

  @override
  bool get hasFooter => footer;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

extension on WidgetTester {
  Future<void> pumpDeckSlide(Deck deck, int index) async {
    view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: deck.effectiveTheme,
        home: Builder(builder: (context) => deck.buildSlide(context, index)),
      ),
    );
    await pump();
  }

  /// The footer bits that are set, from the most significant one.
  String get footerBits {
    final bits = widgetList<Container>(
      find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith("footer_bit_"),
      ),
    );
    return bits
        .map((bit) => (bit.decoration! as BoxDecoration).color == null)
        .map((off) => off ? "0" : "1")
        .join();
  }
}

void main() {
  const deck = Deck(
    title: "Networks",
    slides: [
      _Slide(id: "one"),
      _Slide(id: "two"),
      _Slide(id: "three"),
      _Slide(id: "four"),
      _Slide(id: "five"),
    ],
  );

  testWidgets("the footer shows the deck title and the slide number in bits", (
    tester,
  ) async {
    await tester.pumpDeckSlide(deck, 4);

    expect(
      (find.text("Networks").evaluate().length, tester.footerBits),
      equals((1, "00000101")),
      reason: "Slide 5 of the deck should read 101 in the footer",
    );
    final page = tester.element(find.byType(SlideFooter)).slide.spacing.page;
    expect(
      tester.getRect(find.byKey(const ValueKey("footer_bit_0"))).right,
      equals(1920 - page.right),
      reason: "The bits should end at the right page margin",
    );
  });

  testWidgets("slides can leave out the footer", (tester) async {
    await tester.pumpDeckSlide(
      const Deck(title: "Networks", slides: [_Slide(footer: false)]),
      0,
    );

    expect(
      find.byType(SlideFooter),
      findsNothing,
      reason: "A slide that fills the canvas should not get a footer",
    );
  });

  testWidgets("the footer grows past eight bits for long decks", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const SlideFooter(number: 300),
      ),
    );

    expect(
      tester.footerBits,
      equals(300.toRadixString(2)),
      reason: "Every slide number should stay readable",
    );
  });
}
