import "dart:convert";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/browser_window.dart";

class _Tab implements BrowserTab {
  @override
  String fragment = "";

  @override
  bool canFullscreen = true;

  @override
  bool isTouchOnly = false;

  @override
  bool isPresenter = false;

  int opened = 0;
  bool isClosed = false;
  final _followers = <VoidCallback>[];
  final channels = <_Channel>[];

  @override
  final ValueNotifier<bool> fullscreen = ValueNotifier(false);

  @override
  String get linkId => "link";

  @override
  bool get canOpenPresenter => !isTouchOnly;

  @override
  void replaceFragment(String fragment) => this.fragment = fragment;

  void follow(String link) {
    fragment = link;
    for (final follower in [..._followers]) {
      follower();
    }
  }

  @override
  VoidCallback onFragment(VoidCallback listener) {
    _followers.add(listener);
    return () => _followers.remove(listener);
  }

  @override
  Future<void> setFullscreen({required bool on}) async => fullscreen.value = on;

  @override
  void openPresenter({required int width, required int height}) => opened++;

  @override
  void close() => isClosed = true;

  @override
  TabChannel openChannel(String name) {
    final channel = _Channel(name);
    channels.add(channel);
    return channel;
  }

  @override
  VoidCallback onLeave(VoidCallback listener) => () {};
}

class _Channel implements TabChannel {
  _Channel(this.name);

  final String name;

  @override
  void Function(String message)? onMessage;

  /// What this page told the other tabs.
  final sent = <String>[];

  @override
  void send(String message) => sent.add(message);

  @override
  void close() {}
}

class _Steps extends Slide {
  const _Steps(this.id, {this.onTap});

  @override
  final String id;

  final VoidCallback? onTap;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
    yield ref.stage("two", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => onTap == null
      ? Text(id)
      : Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: const SizedBox(width: 60, height: 60, child: Placeholder()),
          ),
        );
}

final _dock = find.byKey(const ValueKey("presenter_dock"));

extension on WidgetTester {
  Future<Presentor> present({
    String? talk,
    VoidCallback? onTap,
    int? initialSlide,
  }) async {
    final presentation = Presentation(
      slides: [
        _Steps("one", onTap: onTap),
        const _Steps("two"),
      ],
      initialSlide: initialSlide,
      title: "Talk",
    );
    await pumpWidget(
      MaterialApp(
        home: talk == null
            ? presentation
            : SlideLinkScope(talk: talk, child: presentation),
      ),
    );
    await pump(1.seconds);
    return widget<PresentationData>(
      find.byType(PresentationData).first,
    ).presentor;
  }

  Future<void> tapShare(Offset share, PointerDeviceKind kind) async {
    final size = view.physicalSize / view.devicePixelRatio;
    await tapAt(
      Offset(size.width * share.dx, size.height * share.dy),
      kind: kind,
    );
    await pump(300.ms);
  }

  double get dockOpacity => widget<AnimatedOpacity>(_dock).opacity;
}

void main() {
  late _Tab tab;

  void inBrowser() {
    tab = _Tab();
    debugBrowserTab = tab;
    addTearDown(() => debugBrowserTab = null);
  }

  testWidgets("a finger moves the talk by tapping an edge", (tester) async {
    final presentor = await tester.present();
    await tester.tapShare(const Offset(0.9, 0.5), PointerDeviceKind.touch);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The right edge goes on",
    );
    await tester.tapShare(const Offset(0.5, 0.5), PointerDeviceKind.touch);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The middle does nothing",
    );
    await tester.tapShare(const Offset(0.1, 0.5), PointerDeviceKind.touch);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "The left edge goes back",
    );
    await tester.tapShare(const Offset(0.9, 0.5), PointerDeviceKind.mouse);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "On a computer a click may be meant for the window",
    );
  });

  testWidgets("a slide that uses a tap keeps it", (tester) async {
    var taps = 0;
    final presentor = await tester.present(onTap: () => taps++);
    await tester.tap(find.byType(Placeholder));
    await tester.pump(300.ms);
    expect(taps, 1, reason: "The slide gets its tap");
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "And the talk stays",
    );
  });

  testWidgets("the bar has back and next, and shows until a talk in a "
      "browser moves", (tester) async {
    inBrowser();
    final presentor = await tester.present();
    await tester.pump(10.seconds);
    expect(tester.dockOpacity, 1, reason: "A visitor sees the way on");
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pump(300.ms);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "Next goes on",
    );
    await tester.pump(10.seconds);
    expect(tester.dockOpacity, 0, reason: "Then the slides are clean");
    await tester.tapShare(const Offset(0.5, 0.95), PointerDeviceKind.touch);
    expect(tester.dockOpacity, 1, reason: "A tap low down brings it back");
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump(300.ms);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "Back goes back",
    );
    await tester.tapShare(const Offset(0.9, 0.5), PointerDeviceKind.mouse);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "In a browser a click moves too",
    );
    await tester.pump(10.seconds);
  });

  testWidgets("fullscreen is the browser's, and offered where it is", (
    tester,
  ) async {
    inBrowser();
    await tester.present();
    await tester.tap(find.byIcon(Icons.fullscreen_rounded));
    await tester.pump();
    expect(tab.fullscreen.value, isTrue, reason: "The page fills the screen");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    expect(tab.fullscreen.value, isFalse, reason: "F leaves it");

    await tester.pumpWidget(const SizedBox());
    tab.canFullscreen = false;
    await tester.present();
    expect(
      find.byIcon(Icons.fullscreen_rounded),
      findsNothing,
      reason: "No button that does nothing, as on an iPhone",
    );
  });

  testWidgets("every slide has its own address", (tester) async {
    inBrowser();
    tab.fragment = "2.2";
    final presentor = await tester.present(initialSlide: 0);
    expect(
      presentor.position.value,
      const PresentationPosition(1, 1),
      reason: "The link wins over where the talk starts",
    );
    presentor.previousStage();
    expect(tab.fragment, "2", reason: "The address follows the talk");
    tab.follow("1.2");
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The talk follows a link",
    );
    tab.follow("99");
    expect(tab.fragment, "2", reason: "Past the end is the last slide");
    tab.follow("nonsense");
    expect(
      presentor.position.value,
      const PresentationPosition(1),
      reason: "A link that says nothing changes nothing",
    );
  });

  testWidgets("a page with more talks names the talk in the address", (
    tester,
  ) async {
    inBrowser();
    tab.fragment = "other/2";
    final presentor = await tester.present(
      talk: SlideLinks.nameOf(" Queues & Flow: día 1 "),
    );
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "A link into another talk is not for this one",
    );
    expect(tab.fragment, "queues-flow-día-1/1", reason: "It has its name");
    expect(
      SlideLinks.talkIn(tab),
      "queues-flow-día-1",
      reason: "The page can find the talk back",
    );
  });

  testWidgets("P opens the presenter view in a tab of its own", (tester) async {
    inBrowser();
    await tester.present();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(tab.opened, 1, reason: "The browser opened it");
    expect(
      find.byType(PresenterView),
      findsNothing,
      reason: "The slides stay on their own",
    );
    await tester.pump(BrowserSideWindow.patience);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(
      tab.opened,
      2,
      reason: "After a browser kept it shut, the next press asks again",
    );
    await tester.pump(BrowserSideWindow.patience);
  });

  testWidgets("the presenter view stays while it covers the slides", (
    tester,
  ) async {
    inBrowser();
    await tester.present();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    final channel = tab.channels.last;
    channel.onMessage!(
      jsonEncode({
        "kind": "hello",
        "from": "presenter",
        "presenter": true,
        "count": 0,
        "state": <String, Object?>{},
      }),
    );
    channel.sent.clear();
    await tester.pump(BrowserSideWindow.patience);
    expect(
      channel.sent,
      isEmpty,
      reason:
          "A browser draws no frame of a covered window, and the slides "
          "should not close the presenter view for want of one",
    );
  });

  testWidgets("the presenter tab shows the presenter view and closes with it", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    inBrowser();
    tab.isPresenter = true;
    await tester.present();
    expect(find.byType(PresenterView), findsOneWidget, reason: "It is there");
    expect(_dock, findsNothing, reason: "In place of the slides");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(tab.isClosed, isTrue, reason: "P closes the tab");
  });
}
