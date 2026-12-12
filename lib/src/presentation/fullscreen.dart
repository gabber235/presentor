import "package:flutter/foundation.dart";
import "package:presentor/src/presentation/windows.dart";

/// Shows the presentation fullscreen: the slides on one screen and, with a
/// second screen, the presenter view on the other.
///
/// It tells its listeners when [isFullscreen] or [onTwoScreens] changes
/// through its own keys and buttons.
abstract interface class FullscreenController implements Listenable {
  /// Whether the slides are fullscreen.
  bool get isFullscreen;

  /// How many screens are attached. With two or more, the presenter view
  /// gets a screen of its own while the slides are fullscreen.
  int get screenCount;

  /// Whether the slides and the presenter view each fill a screen of their
  /// own, so [swapScreens] can trade them.
  bool get onTwoScreens;

  /// Shows the slides fullscreen on their screen and, with a second screen,
  /// the presenter view's window on the next, as soon as it is open. Does
  /// nothing when already fullscreen.
  Future<void> enter();

  /// Leaves fullscreen. Does nothing when not fullscreen.
  ///
  /// Returns whether the window was fullscreen, so callers can give the key
  /// another meaning when there was nothing to leave.
  Future<bool> exit();

  /// Trades the screens of the slides and the presenter view while
  /// [onTwoScreens], and keeps the slides on their new screen from then on.
  /// Does nothing otherwise.
  Future<void> swapScreens();

  /// Hears that the presenter view's window opened, or closed with `null`.
  /// A presenter window that opens while the slides are fullscreen with a
  /// second screen gets its screen right away.
  void presenterChanged(AppWindow? window);
}
