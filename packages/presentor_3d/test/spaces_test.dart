import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/engine.dart";

class _Plain extends Slide {
  const _Plain();

  @override
  String get id => "plain";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}

Deck _deck(List<PresentationExtension> extensions) =>
    Deck(title: "Plain", slides: const [_Plain()], extensions: extensions);

Future<void> _show(WidgetTester tester, Deck deck) =>
    tester.runAsync(() async {
      await tester.pumpWidget(DeckApp(deck: deck));
      for (var frame = 0; frame < 60; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    });

void main() {
  testWidgets("only a deck that asks for it loads the engine ahead", (
    tester,
  ) async {
    await _show(tester, _deck(const []));
    expect(Engine.loaded, isNull, reason: "A plain deck has no use for it");
    await tester.pumpWidget(const SizedBox());

    await _show(tester, _deck(const [Spaces()]));
    expect(Engine.loaded, isNotNull, reason: "A space comes later in it");
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.takeException(),
      isNull,
      reason: "Leaving the deck halfway breaks nothing",
    );
  });
}
