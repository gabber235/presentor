import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/browser.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/deck_picker.dart";
import "package:presentor_launcher/src/deck_stage.dart";
import "package:presentor_launcher/src/launcher_app.dart";

class _Words extends Slide {
  const _Words(this.id);

  @override
  final String id;

  @override
  Widget build(BuildContext context) => Center(child: Text("slide $id"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

const _talks = {
  "first": Deck(title: "Q&A", slides: [_Words("a"), _Words("b")]),
  "other": Deck(title: "Q A", slides: [_Words("c"), _Words("d")]),
  "party": Deck(title: "🎉", slides: [_Words("e"), _Words("f")]),
};

class _Tab extends Fake implements BrowserTab {
  _Tab(this.fragment);

  @override
  String fragment;

  final _followers = <VoidCallback>[];

  void open(String link) {
    fragment = link;
    for (final follower in [..._followers]) {
      follower();
    }
  }

  @override
  bool get isTouchOnly => true;

  @override
  bool get isPresenter => false;

  @override
  bool get canOpenPresenter => false;

  @override
  bool get canFullscreen => false;

  @override
  ValueListenable<bool> get fullscreen => const AlwaysStoppedAnimation(false);

  @override
  void replaceFragment(String fragment) => this.fragment = fragment;

  @override
  VoidCallback onFragment(VoidCallback listener) {
    _followers.add(listener);
    return () => _followers.remove(listener);
  }
}

void main() {
  _Tab inBrowser(WidgetTester tester, String fragment) {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tab = debugBrowserTab = _Tab(fragment);
    addTearDown(() => debugBrowserTab = null);
    return tab;
  }

  testWidgets("a link opens its talk at its slide, and another its own", (
    tester,
  ) async {
    final tab = inBrowser(tester, "other/2");
    await tester.pumpWidget(const LauncherApp(talks: _talks));
    await tester.pump(1.seconds);
    expect(find.text("slide d"), findsOneWidget, reason: "It is slide two");
    expect(find.byType(DeckPicker), findsNothing, reason: "Without a stop");

    tab.open("first/1");
    await tester.pump();
    await tester.pump(1.seconds);
    expect(find.text("slide a"), findsOneWidget, reason: "The page follows");
    expect(tab.fragment, "first/1", reason: "The address stays true");
    await tester.pumpWidget(const SizedBox());
    await tester.pump(10.seconds);
  });

  testWidgets("a link to a talk that is not there opens the picker", (
    tester,
  ) async {
    inBrowser(tester, "gone/2");
    await tester.pumpWidget(const LauncherApp(talks: _talks));
    await tester.pump();
    expect(find.byType(DeckPicker), findsOneWidget, reason: "To choose one");
    await tester.pumpWidget(const SizedBox());
  });

  for (final deck in _talks.values) {
    testWidgets("the address of ${deck.title} opens that talk again", (
      tester,
    ) async {
      final tab = inBrowser(tester, "");
      await tester.pumpWidget(const LauncherApp(talks: _talks));
      await tester.pump();
      tester
          .widget<DeckPicker>(find.byType(DeckPicker))
          .onStart(DeckSelection(deck));
      await tester.pump();
      await tester.pump(1.seconds);
      final copied = tab.fragment;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(10.seconds);

      inBrowser(tester, copied);
      await tester.pumpWidget(const LauncherApp(talks: _talks));
      await tester.pump(1.seconds);
      expect(
        find.text("slide ${deck.slides.first.id}"),
        findsOneWidget,
        reason: "The link $copied belongs to one talk",
      );
      expect(
        find.byType(DeckPicker),
        findsNothing,
        reason: "The link $copied leaves nothing to choose",
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(10.seconds);
    });
  }
}
