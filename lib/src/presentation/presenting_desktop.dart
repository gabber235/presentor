// See windows.dart for why this reaches into Flutter's internal libraries.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import "dart:ffi" as ffi;
import "dart:io";
import "dart:ui";

import "package:flutter/foundation.dart";
import "package:flutter/src/widgets/_window.dart";
import "package:flutter/src/widgets/_window_macos.dart";
import "package:presentor/src/presentation/aerospace.dart";
import "package:presentor/src/presentation/appkit.dart";
import "package:presentor/src/presentation/presenting.dart";
import "package:presentor/src/presentation/screens.dart";

export "package:presentor/src/presentation/presenting.dart" show Presenting;

/// Whether the native runner lets Dart open windows through Flutter's
/// windowing API.
///
/// On macOS and Windows a runner made for it starts the engine without a
/// window of its own; the runner of a plain `flutter create` opens one for
/// the implicit view. Dart sees an implicit view either way, since the engine
/// always adds it, so the embedder is asked whether that view has a window.
/// On Linux the API calls GTK straight from Dart, so Dart must run on the
/// platform thread, which is the process's main thread. The plain runner of
/// Flutter 3.50 already runs it there.
bool runnerOpensWindows() {
  if (Platform.isLinux) return _onMainThread();
  if (!Platform.isMacOS && !Platform.isWindows) return false;
  final engineId = PlatformDispatcher.instance.engineId;
  if (engineId == null) return false;
  if (Platform.isMacOS) return engineHasNoWindow(engineId);
  return _windowsEngineHasNoWindow(engineId);
}

const _topLevelWindowSymbol =
    "InternalFlutterWindows_WindowManager_GetTopLevelWindowHandle";

/// Whether the Windows Flutter engine numbered [engineId] has no window for
/// its implicit view, asked the way Flutter's windowing API asks for the
/// window of a view. False when the process has no Windows Flutter engine.
bool _windowsEngineHasNoWindow(int engineId) {
  final process = ffi.DynamicLibrary.process();
  if (!process.providesSymbol(_topLevelWindowSymbol)) return false;
  final topLevelWindow = process
      .lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.Int64, ffi.Int64),
        ffi.Pointer<ffi.Void> Function(int, int)
      >(_topLevelWindowSymbol);
  return topLevelWindow(engineId, _implicitViewId) == ffi.nullptr;
}

const _implicitViewId = 0;

bool _onMainThread() {
  try {
    final process = ffi.DynamicLibrary.process();
    final gettid = process.lookupFunction<ffi.Int32 Function(), int Function()>(
      "gettid",
    );
    final getpid = process.lookupFunction<ffi.Int32 Function(), int Function()>(
      "getpid",
    );
    return gettid() == getpid();
  } on ArgumentError {
    // A C library without gettid (glibc before 2.30): stay in one window.
    return false;
  }
}

/// The [Presenting] of the [slides] window: [ScreensPresenting] on macOS,
/// where the app can list the screens, and [WindowPresenting] elsewhere.
Presenting presentingFor(WindowController slides) =>
    Platform.isMacOS ? ScreensPresenting(slides) : WindowPresenting(slides);

/// Shows the [slides] window fullscreen and, with a second screen, the
/// presenter window fullscreen on a screen of its own, whenever it is open.
///
/// The slides get the biggest screen and the presenter the next biggest,
/// until [swap] puts the slides on the presenter's screen; that screen keeps
/// the slides while the app runs and the screen is attached. While the
/// AeroSpace window manager runs, it places the windows, since it moves back
/// any window an app moves itself. Otherwise each window moves to its screen
/// and enters macOS fullscreen there, which gives each screen its own
/// fullscreen space when "Displays have separate Spaces" is on, as it is by
/// default. With one screen the slides enter macOS fullscreen where they
/// are.
///
/// Placing windows takes a while and may fail, so each placement waits for
/// the one before; a failure is reported to [FlutterError.onError].
class ScreensPresenting extends Presenting {
  /// Presents with the [slides] window.
  ScreensPresenting(this.slides);

  /// The window that shows the slides.
  final WindowController slides;

  WindowController? _presenter;

  /// Whether the windows are on screens of their own: from entering
  /// fullscreen with a second screen until leaving it through [exit].
  ///
  /// Leaving fullscreen through the window manager (an AeroSpace key, say)
  /// does not reach this, so the next F leaves through [exit] and puts the
  /// title bars back before another F enters again.
  var _onScreens = false;

  /// How the windows are placed, found on the first placement.
  _Stage? _stage;

  /// The screen the slides were swapped onto, by [Screen.id].
  int? _slidesScreen;

  /// The windows and screens of the last placement, so a placement asked
  /// for again with nothing changed is skipped.
  (WindowController?, ScreenAssignment)? _placed;

  Future<void> _work = Future.value();

  @override
  int get screenCount => nativeScreens().length;

  @override
  bool get isFullscreen => _onScreens || slides.isFullscreen;

  @override
  bool get onTwoScreens => _onScreens && _livePresenter != null;

  WindowController? get _livePresenter => switch (_presenter) {
    final presenter? when !presenter.isDestroyed => presenter,
    _ => null,
  };

  @override
  Future<void> enter() async {
    if (isFullscreen) return;
    if (screenCount < 2) return slides.setFullscreen(true);
    _onScreens = true;
    notifyListeners();
    await _queue(_place);
  }

  @override
  Future<bool> exit() async {
    if (!_onScreens) {
      if (!slides.isFullscreen) return false;
      slides.setFullscreen(false);
      return true;
    }
    _onScreens = false;
    notifyListeners();
    await _queue(() async {
      final stage = _stage;
      _stage = null;
      _placed = null;
      await stage?.hide(slides, _livePresenter);
    });
    return true;
  }

  @override
  Future<void> swap() async {
    if (!onTwoScreens) return;
    _slidesScreen = _assignment().presenter?.id;
    await _queue(_place);
  }

  @override
  void presenterChanged(WindowController? presenter) {
    _presenter = presenter;
    // This is heard while the tree builds, when listeners may not rebuild.
    _queue(() async {
      notifyListeners();
      await _place();
    });
  }

  Future<void> _place() async {
    if (!_onScreens) return;
    final placement = (_livePresenter, _assignment());
    if (placement == _placed) return;
    final stage = _stage ??= await _Stage.find();
    _placed = placement;
    await stage.show(slides, placement.$1, placement.$2);
  }

  ScreenAssignment _assignment() => [
    for (final screen in nativeScreens()) screen.screen,
  ].assign(slides: _slidesScreen);

  Future<void> _queue(Future<void> Function() work) => _work = _work
      .then((_) => work())
      .catchError((Object error, StackTrace stack) {
        _placed = null;
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: "presentor",
            context: ErrorDescription("while placing the presentation windows"),
          ),
        );
      });
}

/// How the windows of a talk are placed on their screens.
sealed class _Stage {
  /// AeroSpace's stage while it runs, the native one otherwise.
  static Future<_Stage> find() async => switch (await _findAeroSpace()) {
    final aerospace? => _AeroSpaceStage(aerospace),
    null => _NativeStage(),
  };

  /// Shows [slides] fullscreen on the slides' screen of [assignment] and
  /// [presenter], when open, on the presenter's. Called again to move them
  /// to other screens.
  Future<void> show(
    WindowController slides,
    WindowController? presenter,
    ScreenAssignment assignment,
  );

  /// Leaves fullscreen.
  Future<void> hide(WindowController slides, WindowController? presenter);
}

/// AeroSpace moves and fills each window. The title bars hide and the menu
/// bar and dock hide until the pointer reaches them, since AeroSpace fills a
/// screen below its menu bar.
class _AeroSpaceStage extends _Stage {
  _AeroSpaceStage(this.aerospace);

  final AeroSpace aerospace;

  /// The monitor the slides were on before presenting, where both windows
  /// return afterwards.
  int? _home;

  /// The app's presentation options before presenting.
  int? _options;

  @override
  Future<void> show(
    WindowController slides,
    WindowController? presenter,
    ScreenAssignment assignment,
  ) async {
    final screens = nativeScreens();
    final monitors = await aerospace.monitors();
    int? monitorAt(int? screenId) =>
        monitors[screens.indexWhere((screen) => screen.id == screenId)];
    int monitorOf(Screen screen) =>
        monitorAt(screen.id) ??
        (throw StateError("AeroSpace has no monitor for ${screen.name}"));
    _home ??= monitorAt(slides.native.screen?.id);
    _options ??= presentationOptions;
    presentationOptions = autoHideMenuBarAndDock;
    final presenterScreen = assignment.presenter;
    final shown = presenterScreen == null ? null : presenter;
    for (final window in [slides, ?shown]) {
      window.native.showTitleBar(shows: false);
    }
    await aerospace.runAll(
      AeroSpace.presentCommands(
        slides: (
          window: slides.native.number,
          monitor: monitorOf(assignment.slides),
        ),
        presenter: shown == null || presenterScreen == null
            ? null
            : (
                window: shown.native.number,
                monitor: monitorOf(presenterScreen),
              ),
      ),
    );
  }

  @override
  Future<void> hide(
    WindowController slides,
    WindowController? presenter,
  ) async {
    try {
      if (_home case final home?) {
        await aerospace.runAll(
          AeroSpace.stopCommands(
            slides: slides.native.number,
            presenter: presenter?.native.number,
            home: home,
          ),
        );
      }
    } finally {
      for (final window in [slides, ?presenter]) {
        window.native.showTitleBar(shows: true);
      }
      if (_options case final options?) presentationOptions = options;
    }
  }
}

/// Each window moves onto its screen and enters macOS fullscreen there.
class _NativeStage extends _Stage {
  @override
  Future<void> show(
    WindowController slides,
    WindowController? presenter,
    ScreenAssignment assignment,
  ) async {
    final placements = [
      (slides, assignment.slides),
      if ((presenter, assignment.presenter) case (
        final presenter?,
        final screen?,
      ))
        (presenter, screen),
    ];
    final screens = nativeScreens();
    for (final (window, screen) in placements) {
      await window.settleFullscreen(false);
      final native = screens.firstWhere((s) => s.id == screen.id);
      window.native.frame = window.native.frame.movedInto(native.visibleFrame);
      await window.settleFullscreen(true);
    }
  }

  @override
  Future<void> hide(
    WindowController slides,
    WindowController? presenter,
  ) async {
    for (final window in [slides, ?presenter]) {
      await window.settleFullscreen(false);
    }
  }
}

extension on WindowController {
  NativeWindow get native =>
      NativeWindow((this as BaseWindowControllerMacOS).windowHandle);

  /// Enters or leaves fullscreen and waits for macOS to finish its animation,
  /// since macOS drops a fullscreen change asked for during another one.
  ///
  /// Patch: Flutter's window tells its listeners of resizes but not when
  /// fullscreen begins or ends, so this checks every frame's worth of time,
  /// for at most two seconds. TODO: wait for that event instead once
  /// WindowController reports fullscreen changes (its listeners hear of
  /// them, or a delegate method such as onWindowFullscreenChanged exists).
  Future<void> settleFullscreen(bool fullscreen) async {
    if (isFullscreen == fullscreen) return;
    setFullscreen(fullscreen);
    for (var i = 0; i < 120 && isFullscreen != fullscreen; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }
}

extension on Rect {
  /// This rectangle moved, and shrunk where needed, to lie within [bounds].
  Rect movedInto(Rect bounds) {
    final size = Size(
      width.clamp(0, bounds.width),
      height.clamp(0, bounds.height),
    );
    return Rect.fromCenter(
      center: bounds.center,
      width: size.width,
      height: size.height,
    );
  }
}

/// Where AeroSpace's command line is commonly installed. An app started from
/// the Dock or Finder gets a minimal PATH without these.
const _aerospaceExecutables = [
  "aerospace",
  "/run/current-system/sw/bin/aerospace",
  "/opt/homebrew/bin/aerospace",
  "/usr/local/bin/aerospace",
];

/// The running AeroSpace, or `null` when it is not installed or not running.
Future<AeroSpace?> _findAeroSpace() async {
  for (final executable in _aerospaceExecutables) {
    final aerospace = AeroSpace((arguments) async {
      final result = await Process.run(executable, arguments);
      if (result.exitCode != 0) {
        throw ProcessException(
          executable,
          arguments,
          "${result.stderr}".trim(),
          result.exitCode,
        );
      }
      return "${result.stdout}";
    });
    try {
      await aerospace.monitors();
      return aerospace;
    } on ProcessException {
      continue;
    }
  }
  return null;
}
