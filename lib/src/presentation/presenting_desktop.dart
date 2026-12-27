// See windows.dart for why this reaches into Flutter's internal libraries.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import "dart:ffi" as ffi;
import "dart:io";
import "dart:ui";

import "package:flutter/foundation.dart";
import "package:flutter/src/widgets/_window.dart";
import "package:flutter/src/widgets/_window_linux.dart";
import "package:flutter/src/widgets/_window_macos.dart";
import "package:flutter/widgets.dart"
    show WidgetsBinding, WidgetsBindingObserver;
import "package:presentor/presentor.dart" show NumDurationExtensions;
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

/// Keeps the GTK view alive until engine shutdown. Flutter 3.50 can still
/// rasterize into a view after the embedder has destroyed its surface.
bool hideInsteadOfDestroy(WindowController window) {
  if (!Platform.isLinux) return false;
  final handle = (window as BaseWindowControllerLinux).windowHandle;
  _hide(handle);
  window.setFullscreen(false);
  return true;
}

typedef _Handle = ffi.Pointer<ffi.Void>;

/// Flutter 3.50 clears EGL after realizing the implicit view only. A new
/// X11 view can leave the raster context current on the platform thread,
/// preventing GTK from binding its GLX context for the first draw.
void releaseWindowContext() {
  if (!Platform.isLinux) return;
  final display = _currentDisplay();
  if (display == ffi.nullptr) return;
  _bind(display, ffi.nullptr, ffi.nullptr, ffi.nullptr);
}

final _egl = ffi.DynamicLibrary.open("libEGL.so.1");
final _currentDisplay = _egl
    .lookupFunction<_Handle Function(), _Handle Function()>(
      "eglGetCurrentDisplay",
    );
final _bind = _egl
    .lookupFunction<
      ffi.Uint32 Function(_Handle, _Handle, _Handle, _Handle),
      int Function(_Handle, _Handle, _Handle, _Handle)
    >("eglMakeCurrent");

final _hide = ffi.DynamicLibrary.process()
    .lookupFunction<ffi.Void Function(_Handle), void Function(_Handle)>(
      "gtk_widget_hide",
    );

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

/// Presents on the displays reported by the running desktop embedder.
Presenting presentingFor(WindowController slides) => ScreensPresenting(slides);

/// Keeps the slides on their chosen screen across swaps and display changes.
class ScreensPresenting extends Presenting with WidgetsBindingObserver {
  /// Presents with the [slides] window.
  ScreensPresenting(this.slides, {this.displays}) {
    _screens = _readScreens();
    WidgetsBinding.instance.addObserver(this);
    slides.addListener(_windowChanged);
  }

  /// Displays supplied by an embedder which implements Flutter display placement.
  final Iterable<Display> Function()? displays;

  /// The audience window.
  final WindowController slides;

  WindowController? _presenter;
  late List<Screen> _screens;
  bool _presenting = false;
  bool _changing = false;
  _Stage? _stage;
  int? _slidesScreen;
  (WindowController?, ScreenAssignment)? _placed;
  Future<void> _work = Future.value();

  Iterable<Display> get _displays =>
      displays?.call() ?? PlatformDispatcher.instance.displays;

  List<Screen> _readScreens() => Platform.isMacOS && displays == null
      ? [for (final native in nativeScreens()) native.screen]
      : [
          for (final display in _displays)
            Screen(
              id: display.id,
              name: "Display ${display.id}",
              frame: Offset.zero & (display.size / display.devicePixelRatio),
              pixelSize: display.size,
              physicalSize: Size.zero,
            ),
        ];

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    slides.removeListener(_windowChanged);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (slides.isDestroyed) return;
    final next = _readScreens();
    if (listEquals(next, _screens)) return;
    _screens = next;
    if (_presenting && next.length < 2) _presenter = null;
    _queue(() async {
      notifyListeners();
      await _place();
    });
  }

  void _windowChanged() {
    if (_changing || slides.isDestroyed || _stage is _AeroSpaceStage) return;
    if (_presenting == slides.isFullscreen) return;
    _presenting = slides.isFullscreen;
    if (!_presenting) {
      _placed = null;
      _stage = null;
      _livePresenter?.setFullscreen(false);
    }
    notifyListeners();
  }

  @override
  int get screenCount => _screens.length;

  @override
  bool get isFullscreen => _presenting;

  @override
  bool get onTwoScreens =>
      _presenting && screenCount > 1 && _livePresenter != null;

  WindowController? get _livePresenter => switch (_presenter) {
    final presenter? when !presenter.isDestroyed => presenter,
    _ => null,
  };

  @override
  Future<void> enter() async {
    if (_presenting) return;
    _presenting = true;
    notifyListeners();
    await _queue(_place);
  }

  @override
  Future<bool> exit() async {
    if (!_presenting) return false;
    _presenting = false;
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
    _slidesScreen = _screens.assign(slides: _slidesScreen).presenter?.id;
    await _queue(_place);
  }

  @override
  void presenterChanged(WindowController? presenter) {
    _presenter = presenter;
    _queue(() async {
      notifyListeners();
      await _place();
    });
  }

  Future<void> _place() async {
    if (!_presenting || _screens.isEmpty || slides.isDestroyed) return;
    final assignment = _screens.assign(slides: _slidesScreen);
    final placement = (onTwoScreens ? _livePresenter : null, assignment);
    if (placement == _placed) return;
    final stage = _stage ??= Platform.isMacOS && displays == null
        ? await _Stage.find()
        : _DisplayStage(
            () => _displays.toList(),
            gtk: Platform.isLinux && displays == null,
          );
    if (!_presenting || slides.isDestroyed) return;
    await stage.show(slides, placement.$1, assignment);
    _placed = placement;
  }

  Future<void> _queue(Future<void> Function() work) => _work = _work
      .then((_) async {
        _changing = true;
        try {
          await work();
        } finally {
          _changing = false;
        }
      })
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

class _DisplayStage extends _Stage {
  _DisplayStage(this.displays, {required this.gtk});

  final List<Display> Function() displays;
  final bool gtk;
  final _placed = <WindowController, Screen>{};

  @override
  Future<void> show(
    WindowController slides,
    WindowController? presenter,
    ScreenAssignment assignment,
  ) async {
    _placed.removeWhere((window, _) => window != slides && window != presenter);
    final targets = {
      slides: assignment.slides,
      if (presenter != null && assignment.presenter != null)
        presenter: assignment.presenter!,
    };
    for (final MapEntry(key: window, value: screen) in targets.entries) {
      if (window.isDestroyed || _placed[window] == screen) continue;
      final outputs = displays();
      final index = outputs.indexWhere((display) => display.id == screen.id);
      if (index < 0) continue;
      if (window.isFullscreen) window.setFullscreen(false);
      if (gtk) {
        final handle = (window as BaseWindowControllerLinux).windowHandle;
        _fullscreenOnMonitor(handle, _defaultScreen(), index);
      } else {
        window.setFullscreen(true, display: outputs[index]);
      }
      _placed[window] = screen;
    }
  }

  @override
  Future<void> hide(
    WindowController slides,
    WindowController? presenter,
  ) async {
    for (final window in [slides, ?presenter]) {
      if (!window.isDestroyed) window.setFullscreen(false);
    }
    _placed.clear();
  }
}

final _defaultScreen = ffi.DynamicLibrary.process()
    .lookupFunction<_Handle Function(), _Handle Function()>(
      "gdk_screen_get_default",
    );
final _fullscreenOnMonitor = ffi.DynamicLibrary.process()
    .lookupFunction<
      ffi.Void Function(_Handle, _Handle, ffi.Int32),
      void Function(_Handle, _Handle, int)
    >("gtk_window_fullscreen_on_monitor");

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
    final monitors = await aerospace.monitors();
    if (slides.isDestroyed || (presenter?.isDestroyed ?? false)) return;
    final screens = nativeScreens();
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
    for (final (window, screen) in placements) {
      if (window.isDestroyed) continue;
      if (window.isFullscreen && window.native.screen?.id == screen.id) {
        continue;
      }
      await window.settleFullscreen(false);
      if (window.isDestroyed) continue;
      final native = nativeScreens()
          .where((s) => s.id == screen.id)
          .firstOrNull;
      if (native == null) continue;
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
    if (isDestroyed || isFullscreen == fullscreen) return;
    setFullscreen(fullscreen);
    for (
      var i = 0;
      i < 120 && !isDestroyed && isFullscreen != fullscreen;
      i++
    ) {
      await Future<void>.delayed(16.ms);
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

/// Optional integration for unsandboxed launches under a tiling window manager.
Future<AeroSpace?> _findAeroSpace() async {
  final executable = Platform.environment["PRESENTOR_AEROSPACE"];
  if (executable == null || executable.isEmpty) return null;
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
    return null;
  }
}
