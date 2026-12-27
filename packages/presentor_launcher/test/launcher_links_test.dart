import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/browser.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/deck_picker.dart";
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

const _talks = [
  Deck(title: "First talk", slides: [_Words("a"), _Words("b")]),
  Deck(title: "Other talk", slides: [_Words("c"), _Words("d")]),
];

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
    final tab = inBrowser(tester, "other-talk/2");
    await tester.pumpWidget(const LauncherApp(talks: _talks));
    await tester.pump(1.seconds);
    expect(find.text("slide d"), findsOneWidget, reason: "It is slide two");
    expect(find.byType(DeckPicker), findsNothing, reason: "Without a stop");

    tab.open("first-talk/1");
    await tester.pump();
    await tester.pump(1.seconds);
    expect(find.text("slide a"), findsOneWidget, reason: "The page follows");
    expect(tab.fragment, "first-talk/1", reason: "The address stays true");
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
}
