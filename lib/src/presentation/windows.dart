// TODO: Flutter's windowing API is experimental, and flutter_tools enables it
// only on the master channel (`windowingFeature` in
// packages/flutter_tools/lib/src/features.dart). This file switches it on by
// hand on stable, through Flutter's internal libraries. Remove the hack once
// the stable channel offers the feature, which is when
// `flutter config --enable-windowing` succeeds on stable (features.dart then
// lists `stable: FeatureChannelSetting(available: true)` for it): run with
// that flag instead, drop the `isWindowingEnabled = true` line and the two
// `flutter/src` imports for the public ones, and delete these ignores.
// The native runner changes (see runnerOpensWindows) stay, since the public
// API needs them too.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import "dart:async";
import "dart:ui" show AppExitResponse, AppExitType;

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:flutter/src/foundation/_features.dart" as features;
import "package:flutter/src/widgets/_window.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/browser_window.dart";
import "package:presentor/src/presentation/presenting.dart"
    if (dart.library.ffi) "package:presentor/src/presentation/presenting_desktop.dart";

WindowController? _mainWindow;

bool get _isDesktop =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      _ => false,
    };

/// Runs [app] like [runApp], in a desktop window that may open more windows,
/// such as the presenter view.
///
/// On macOS, Windows and Linux, when the native runner lets Dart open windows
/// (see `runnerOpensWindows`), the app gets a window of [size] named [title],
/// and quits when that window closes. On macOS and Windows such a runner
/// starts the engine without a window of its own; on Linux the plain
/// `flutter create` runner already qualifies. Elsewhere, such as on the plain
/// macOS and Windows runners, on the web and on mobile platforms, this is
/// [runApp]: the app has the single window the runner made, and
/// [canOpenWindows] is false.
///
/// With [opens], which is called once the app can read its assets, the app shows
/// nothing before that ends, or for [_longestHold] at most. So a window that
/// comes with the first frame comes with what the app opens with. What goes
/// wrong in it is reported, and the app opens without.
void runPresentor(
  Widget app, {
  required String title,
  Size size = const Size(1280, 720),
  Future<void> Function()? opens,
}) {
  if (!_isDesktop || !runnerOpensWindows()) {
    leaveAddressAlone();
    WidgetsFlutterBinding.ensureInitialized()._holdFirstFrame(opens);
    runApp(app);
    return;
  }

  features.isWindowingEnabled = true;
  WidgetsFlutterBinding.ensureInitialized()._holdFirstFrame(opens);
  final window = _mainWindow = WindowController(
    size: size,
    title: title,
    delegate: _QuitWhenClosed(),
  );
  releaseWindowContext();
  runWidget(
    WindowManager(
      initialWindows: [
        WindowEntry(controller: window, builder: (context) => app),
      ],
    ),
  );
  // Patch: the first frames of a window made from Dart reach
  // SchedulerBinding.handleBeginFrame with a raw time stamp of zero, while
  // later frames carry the time since the machine started. The frame clock
  // is anchored on the first of them, so it counts from boot and
  // Presentor.elapsed jumps by the machine's uptime. Starting a new epoch
  // after every frame stamped zero anchors the clock on the first real
  // time stamp instead.
  // TODO: remove once Flutter stamps those frames properly. To check, delete
  // this call and _anchorFrameClock, open a deck and show the timer (T): it
  // must start at 0:00 instead of the machine's uptime.
  WidgetsBinding.instance.addPostFrameCallback(_anchorFrameClock);
}

const _longestHold = Duration(seconds: 2);

extension on WidgetsBinding {
  void _holdFirstFrame(Future<void> Function()? opens) {
    if (opens == null) return;
    deferFirstFrame();
    unawaited(
      Future.sync(opens)
          .timeout(_longestHold, onTimeout: () {})
          .catchError(_report)
          .whenComplete(allowFirstFrame),
    );
  }

  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: "presentor",
          context: ErrorDescription("while reading what the app opens with"),
        ),
      );
}

void _anchorFrameClock(Duration _) {
  final binding = SchedulerBinding.instance;
  if (binding.currentSystemFrameTimeStamp != Duration.zero) return;
  binding
    ..resetEpoch()
    ..addPostFrameCallback(_anchorFrameClock);
}

class _QuitWhenClosed with WindowControllerDelegate {
  bool _isClosing = false;

  @override
  void onWindowCloseRequested(WindowController controller) {
    if (_isClosing) return;
    _isClosing = true;
    unawaited(
      closeOnceSaved(controller.destroy).whenComplete(() => _isClosing = false),
    );
  }

  @override
  void onWindowDestroyed() {
    super.onWindowDestroyed();
    ServicesBinding.instance.exitApplication(AppExitType.required);
  }
}

/// Calls [close] once everything that listens for the app to exit
/// ([AppLifecycleListener.onExitRequested]) saved what it holds, or not at
/// all when one of them keeps the app open.
///
/// Closing the main window ends the app without asking them, so it asks
/// here, as quitting the app does.
@visibleForTesting
Future<void> closeOnceSaved(VoidCallback close) async {
  final response = await WidgetsBinding.instance.handleRequestAppExit();
  if (response == AppExitResponse.exit) close();
}

/// Whether the app can open windows besides its own, which it can once
/// [runPresentor] started it on a desktop runner that allows it, and in the
/// browser of a computer, where the window is another tab of the page.
bool get canOpenWindows =>
    _mainWindow != null || (browserTab?.canOpenPresenter ?? false);

/// Whether the app can fill the screen. Only a phone's browser that keeps
/// its bars cannot.
bool get canFullscreen => browserTab?.canFullscreen ?? true;

/// A window the app opened, such as the presenter view's.
extension type AppWindow._(WindowController _controller) {}

/// Shows the window [runPresentor] opened fullscreen and, with a
/// second screen, the presenter window fullscreen on a screen of its own.
///
/// In a browser the page fills the screen, where it can ([canFullscreen]).
/// Does nothing when [runPresentor] did not open the window, such as on
/// mobile platforms, on a plain macOS or Windows runner and in tests.
class WindowFullscreenController implements FullscreenController {
  /// Creates the controller.
  const WindowFullscreenController();

  static Presenting? _presenting;

  /// The one [Presenting] of the main window, made once that window exists.
  static Presenting? get _ofMainWindow => switch ((_mainWindow, browserTab)) {
    (final window?, _) => _presenting ??= presentingFor(window),
    (_, final tab?) => BrowserPresenting.of(tab),
    _ => null,
  };

  @override
  void addListener(VoidCallback listener) =>
      _ofMainWindow?.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _ofMainWindow?.removeListener(listener);

  @override
  bool get isFullscreen => _ofMainWindow?.isFullscreen ?? false;

  @override
  int get screenCount => _ofMainWindow?.screenCount ?? 1;

  @override
  bool get onTwoScreens => _ofMainWindow?.onTwoScreens ?? false;

  @override
  Future<void> enter() async => _ofMainWindow?.enter();

  @override
  Future<bool> exit() async => await _ofMainWindow?.exit() ?? false;

  @override
  Future<void> swapScreens() async => _ofMainWindow?.swap();

  @override
  void presenterChanged(AppWindow? window) =>
      _ofMainWindow?.presenterChanged(window?._controller);
}

/// Shows [window] in a window of its own next to [child], while [window] is
/// not `null`.
///
/// The window belongs to this place in the tree: [window] sees the same
/// inherited widgets as [child], such as the theme and the presentation, but
/// gets the size, overlay and focus of its own window. It opens at [size]
/// with [title] and closes when [window] turns `null` or this widget goes.
/// When the presenter closes it, [onCloseRequested] is called; set [window]
/// to `null` there to let it close. [onWindowChanged] hears of the window
/// when it opens, and of `null` when it closes.
///
/// Without [canOpenWindows] only [child] is shown. In a browser the window is
/// another tab that opens the same page and shows [window] there
/// ([BrowserSideWindow]).
class SideWindow extends StatefulWidget {
  /// Creates a side window that shows [window] next to [child].
  const SideWindow({
    required this.child,
    required this.window,
    required this.title,
    required this.onCloseRequested,
    this.onWindowChanged,
    this.size = const Size(1280, 800),
    this.openElsewhere,
    super.key,
  });

  /// Whether the window is open in a tab of the browser, also in one this page
  /// did not open itself, such as after a reload, or `null` outside a
  /// browser. It is read when it matters instead of on the next build, since a
  /// browser draws no frame of a page that the window covers.
  final ValueListenable<bool>? openElsewhere;

  /// What shows in the main window.
  final Widget child;

  /// What shows in the side window, or `null` to close it.
  final Widget? window;

  /// The title of the side window.
  final String title;

  /// The size the side window opens at.
  final Size size;

  /// Called when the presenter closes the side window.
  final VoidCallback onCloseRequested;

  /// Called with the side window when it opens, and with `null` when it closes.
  final ValueChanged<AppWindow?>? onWindowChanged;

  @override
  // ignore: no_logic_in_create_state, a browser has its own kind of window.
  State<SideWindow> createState() => switch (browserTab) {
    final tab? => BrowserSideWindow(tab),
    null => _SideWindowState(),
  };
}

class _SideWindowState extends State<SideWindow> {
  static final _hidden = <_SideController>[];
  _SideController? _side;

  WindowController? get _controller => _side?.window;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SideWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    if (oldWidget.title != widget.title) _controller?.setTitle(widget.title);
  }

  void _sync() {
    final wanted = widget.window != null && canOpenWindows;
    if (wanted && _controller == null) {
      final side = _side =
          (_hidden.isEmpty
                ? _SideController(widget)
                : (_hidden.removeLast()..show(widget)))
            ..onCloseRequested = () => widget.onCloseRequested();
      widget.onWindowChanged?.call(AppWindow._(side.window));
      return;
    }
    if (!wanted && _controller != null) _close();
  }

  void _close() {
    final side = _side;
    _side = null;
    if (side == null) return;
    side.onCloseRequested = null;
    widget.onWindowChanged?.call(null);
    final controller = side.window;
    if (controller.isDestroyed) return;
    if (hideInsteadOfDestroy(controller)) {
      _hidden.add(side);
      return;
    }
    // Patch: destroying a window makes the engine run Dart's pending
    // microtasks and draw a frame right away (Flutter 3.50). This runs while
    // the tree builds, when neither is allowed, and so would a post-frame
    // callback, so the window goes in a task of its own once the frame is
    // over. TODO: destroy it right here once closing the presenter view (P)
    // and leaving a lesson with it open report no framework error without
    // the Timer.
    Timer.run(() {
      if (!controller.isDestroyed) controller.destroy();
    });
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final window = widget.window;
    return ViewAnchor(
      view: controller == null || window == null
          ? null
          : Window(
              controller: controller,
              child: _OwnWindow(child: window),
            ),
      child: widget.child,
    );
  }
}

class _SideController with WindowControllerDelegate {
  _SideController(SideWindow widget) {
    window = WindowController(
      size: widget.size,
      title: widget.title,
      delegate: this,
    );
    releaseWindowContext();
  }

  late final WindowController window;
  VoidCallback? onCloseRequested;

  void show(SideWindow widget) {
    window
      ..setTitle(widget.title)
      ..setSize(widget.size)
      ..activate();
  }

  @override
  void onWindowCloseRequested(WindowController controller) =>
      onCloseRequested?.call();
}

/// Gives [child] the media query, overlay and focus of the window it is in,
/// instead of those of the window whose tree it belongs to.
class _OwnWindow extends StatelessWidget {
  const _OwnWindow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.fromView(
      view: View.of(context),
      child: FocusScope(autofocus: true, child: Overlay.wrap(child: child)),
    );
  }
}
