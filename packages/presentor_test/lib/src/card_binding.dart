import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";

/// Shows slides the way `flutter test` does, step by step in a time of its own,
/// inside a built app. Flutter draws there on the graphics card, which its test
/// program cannot.
///
/// Nothing reaches a window: the slides have a view that only they know, and
/// pictures of it are all that comes out. So the app needs no window at all.
///
/// Flutter's own parts tell a test by the variables that `flutter test` starts
/// it with. Start the app with the same ones, so that a slide is the same in
/// both.
class CardBinding extends AutomatedTestWidgetsFlutterBinding {
  late final _unseen = _Unseen(ui.PlatformDispatcher.instance);

  @override
  TestPlatformDispatcher get platformDispatcher => _unseen;
}

class _Unseen extends TestPlatformDispatcher {
  _Unseen(ui.PlatformDispatcher platform) : super(platformDispatcher: platform);

  late final _view = TestFlutterView(
    view: _UnseenView(),
    platformDispatcher: this,
    display: TestDisplay(this, _UnseenDisplay()),
  );

  @override
  TestFlutterView get implicitView => _view;

  @override
  Iterable<TestFlutterView> get views => [_view];

  @override
  TestFlutterView? view({required int id}) => id == _view.viewId ? _view : null;

  @override
  Iterable<TestDisplay> get displays => [_view.display];
}

class _UnseenView implements ui.FlutterView {
  @override
  int get viewId => 0;

  @override
  double get devicePixelRatio => 1;

  @override
  ui.Size get physicalSize => const ui.Size(1920, 1080);

  @override
  ui.ViewConstraints get physicalConstraints =>
      ui.ViewConstraints.tight(physicalSize);

  @override
  ui.ViewPadding get padding => ui.ViewPadding.zero;

  @override
  ui.ViewPadding get viewPadding => ui.ViewPadding.zero;

  @override
  ui.ViewPadding get viewInsets => ui.ViewPadding.zero;

  @override
  ui.ViewPadding get systemGestureInsets => ui.ViewPadding.zero;

  @override
  List<ui.DisplayFeature> get displayFeatures => const [];

  @override
  ui.GestureSettings get gestureSettings => const ui.GestureSettings();

  @override
  void render(ui.Scene scene, {ui.Size? size}) {}

  @override
  void updateSemantics(ui.SemanticsUpdate update) {}

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnseenDisplay implements ui.Display {
  @override
  int get id => 0;

  @override
  double get devicePixelRatio => 1;

  @override
  double get refreshRate => 60;

  @override
  ui.Size get size => const ui.Size(1920, 1080);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
