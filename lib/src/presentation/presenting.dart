// See windows.dart for why this reaches into Flutter's internal libraries.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import "package:flutter/foundation.dart";
import "package:flutter/src/widgets/_window.dart";

/// How the slides window and the presenter window are shown while
/// presenting. [presentingFor] picks the one for the platform.
abstract class Presenting extends ChangeNotifier {
  /// How many screens are attached.
  int get screenCount;

  /// Whether the slides are fullscreen.
  bool get isFullscreen;

  /// Whether the slides and the presenter view are each on a screen of their own.
  bool get onTwoScreens;

  /// Shows the slides fullscreen, and the presenter view on another screen when there is one.
  Future<void> enter();

  /// Leaves fullscreen; returns whether the slides were fullscreen.
  Future<bool> exit();

  /// Swaps the screens of the slides and the presenter view.
  Future<void> swap();

  /// Tells it that the presenter window opened, closed or changed.
  void presenterChanged(WindowController? presenter);
}

/// Whether the native runner lets Dart open windows through Flutter's
/// windowing API. Where the screens cannot be listed (the web, and builds
/// without `dart:ffi`) it never does; presenting_desktop.dart checks on the
/// desktop.
bool runnerOpensWindows() => false;

/// Whether the native view was hidden for reuse instead of being destroyed.
bool hideInsteadOfDestroy(WindowController window) => false;

/// Releases any graphics context borrowed while opening a window.
void releaseWindowContext() {}

/// The [Presenting] of the [slides] window. Where the screens cannot be
/// listed (the web, which has no windows, and builds without `dart:ffi`) it
/// is [WindowPresenting]; presenting_desktop.dart picks on the desktop.
Presenting presentingFor(WindowController slides) => WindowPresenting(slides);

/// Shows the [slides] window fullscreen on the screen it is on, and leaves
/// the presenter window where it is.
class WindowPresenting extends Presenting {
  /// Presents with the [slides] window.
  WindowPresenting(this.slides);

  /// The window that shows the slides.
  final WindowController slides;

  @override
  int get screenCount => 1;

  @override
  bool get isFullscreen => slides.isFullscreen;

  @override
  bool get onTwoScreens => false;

  @override
  Future<void> enter() async => slides.setFullscreen(true);

  @override
  Future<bool> exit() async {
    if (!slides.isFullscreen) return false;
    slides.setFullscreen(false);
    return true;
  }

  @override
  Future<void> swap() async {}

  @override
  void presenterChanged(WindowController? presenter) {}
}
