// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import "dart:async";
import "dart:ui";
import "package:flutter/foundation.dart";
import "package:flutter/src/widgets/_window.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/src/presentation/appkit.dart";
import "package:presentor/src/presentation/presenting_desktop.dart";
import "package:presentor/src/presentation/screens.dart";

class _Display implements Display {
  const _Display(this.id, this.size);
  @override
  final int id;
  @override
  final Size size;
  @override
  double get devicePixelRatio => 1;
  @override
  double get refreshRate => 60;
}

class _Window extends ChangeNotifier implements WindowController {
  @override
  bool isDestroyed = false;

  @override
  bool isFullscreen = false;

  final placements = <int?>[];

  @override
  void setFullscreen(bool fullscreen, {Display? display}) {
    isFullscreen = fullscreen;
    if (fullscreen) placements.add(display?.id);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test("a screen list can safely outlive a display change", () {
    expect(
      nativeScreens,
      isA<List<Screen> Function()>(),
      reason: "AppKit must return snapshots, never borrowed display handles",
    );
  });
  test("closing notes while AeroSpace stops restores the desktop", () async {
    final slides = _Window();
    final presenter = _Window();
    final stopped = Completer<void>();
    final restored = <Object>[];
    final hiding = restoreAfterPresenting(
      [slides, presenter],
      stop: () => stopped.future,
      restoreTitleBar: (window) {
        if (window.isDestroyed) throw StateError("Window closed");
        restored.add(window);
      },
      restoreOptions: () => restored.add("menu and dock"),
    );
    presenter.isDestroyed = true;
    stopped.complete();
    await hiding;
    expect(restored, [
      "menu and dock",
      slides,
    ], reason: "restore app options first and only touch surviving windows");
  });

  testWidgets("presenting across display changes and swapping screens", (
    tester,
  ) async {
    final slides = _Window();
    final presenter = _Window();
    final laptop = tester.view.display;
    const projector = _Display(15, Size(3840, 2160));
    final outputs = <Display>[laptop, projector];
    final stage = ScreensPresenting(slides, displays: () => outputs);
    addTearDown(stage.dispose);
    await stage.enter();
    slides.setFullscreen(false);
    expect(
      stage.isFullscreen,
      isFalse,
      reason: "The desktop can exit fullscreen outside the dock",
    );
    await stage.enter();
    expect(
      slides.isFullscreen,
      isTrue,
      reason: "The dock must restore fullscreen after the desktop leaves it",
    );
    stage.presenterChanged(presenter);
    await tester.pump();
    expect(
      stage.onTwoScreens,
      isTrue,
      reason: "Each window should be placed on a separate display",
    );
    expect(
      slides.placements.last,
      projector.id,
      reason: "The larger output should get the talk",
    );
    await stage.swap();
    expect(
      slides.placements.last,
      laptop.id,
      reason: "Swap should move the slides onto the laptop",
    );
    expect(
      presenter.placements.last,
      projector.id,
      reason: "Swap should move the notes onto the projector",
    );
    outputs.remove(projector);
    tester.binding.handleMetricsChanged();
    await tester.pump();
    expect(
      stage.onTwoScreens,
      isFalse,
      reason: "A disconnected projector cannot host notes",
    );
    expect(
      slides.isFullscreen,
      isTrue,
      reason: "Removing a projector should keep the slides fullscreen",
    );
    await stage.exit();
    expect(
      slides.isFullscreen,
      isFalse,
      reason: "Exit must restore the slide window",
    );
  });
}
