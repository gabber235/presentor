// The few AppKit calls presenting on two screens needs, made through the
// Objective-C runtime with `dart:ffi`. macOS only.
//
// Rectangles are in AppKit's desktop coordinates: points, with the origin at
// the bottom left of the main screen.

import "dart:ffi" hide Size;
import "dart:ui";

import "package:ffi/ffi.dart";
import "package:presentor/src/presentation/screens.dart";

/// The screens attached, in AppKit's order: the main screen first.
List<Screen> nativeScreens() {
  final screens = _send0(_class("NSScreen"), "screens");
  return [
    for (var i = 0; i < _sendInt0(screens, "count"); i++)
      _NativeScreen(
        Pointer.fromAddress(_sendInt1(screens, "objectAtIndex:", i)),
      ).screen,
  ];
}

/// Whether the Flutter engine numbered [engineId] has no view controller for
/// its implicit view (`FlutterEngine.viewController`), which is when the
/// runner started it without a window.
///
/// False when the process has no macOS Flutter engine, as under
/// `flutter test`.
bool engineHasNoWindow(int engineId) {
  final engineClass = _class("FlutterEngine");
  if (engineClass == nullptr) return false;
  final engine = _sendInt1(engineClass, "engineForIdentifier:", engineId);
  if (engine == 0) return false;
  return _sendInt0(Pointer.fromAddress(engine), "viewController") == 0;
}

/// The app's presentation options (`NSApplicationPresentationOptions`).
int get presentationOptions => _sendInt0(_application, "presentationOptions");

set presentationOptions(int options) =>
    _sendVoidInt(_application, "setPresentationOptions:", options);

/// The [presentationOptions] that hide the menu bar and the dock until the
/// pointer reaches them, while this app is active.
const autoHideMenuBarAndDock = 1 << 0 | 1 << 2;

Pointer<Void> get _application =>
    _send0(_class("NSApplication"), "sharedApplication");

/// A screen as AppKit sees it (`NSScreen`).
extension type _NativeScreen(Pointer<Void> _screen) {
  /// The screen in the shape the rest of the presentation uses.
  Screen get screen {
    final frame = this.frame;
    final scale = _sendDouble0(_screen, "backingScaleFactor");
    final id = this.id;
    final millimetres = _displayScreenSize(id);
    return Screen(
      id: id,
      name: name,
      frame: frame,
      visibleFrame: visibleFrame,
      pixelSize: frame.size * scale,
      physicalSize: Size(millimetres.width, millimetres.height),
    );
  }

  /// The display's number (`CGDirectDisplayID`), as [Screen.id].
  int get id {
    final number = _sendInt1(
      _send0(_screen, "deviceDescription"),
      "objectForKey:",
      _string("NSScreenNumber").address,
    );
    return _sendInt0(Pointer.fromAddress(number), "unsignedIntValue");
  }

  /// The name macOS shows for the screen.
  String get name =>
      _dartString(_send0(_screen, "localizedName")) ?? "Unnamed screen";

  /// Where the screen is, in AppKit's coordinates.
  Rect get frame => _sendRect(_screen, "frame").toRect();

  /// The part of the screen outside the menu bar and the dock.
  Rect get visibleFrame => _sendRect(_screen, "visibleFrame").toRect();
}

/// A window as AppKit sees it (`NSWindow`).
extension type NativeWindow(Pointer<Void> _window) {
  /// The window's number, which AeroSpace uses as its window id.
  int get number => _sendInt0(_window, "windowNumber");

  /// The screen most of the window is on, or `null` when it is off screen.
  int? get screenId {
    final screen = _send0(_window, "screen");
    return screen == nullptr ? null : _NativeScreen(screen).id;
  }

  /// Where the window is, in AppKit's coordinates.
  Rect get frame => _sendRect(_window, "frame").toRect();

  /// Moves and resizes the window to [frame].
  set frame(Rect frame) => _setFrame(
    _window,
    _selector("setFrame:display:"),
    frame.toCGRect(),
    true,
  );

  /// Shows or hides the title bar: its title and its close, minimize and
  /// zoom buttons, above the content. Without it the content fills the
  /// window.
  void showTitleBar({required bool shows}) {
    final mask = _sendInt0(_window, "styleMask");
    _sendVoidInt(
      _window,
      "setStyleMask:",
      shows ? mask & ~_fullSizeContentView : mask | _fullSizeContentView,
    );
    _sendVoidBool(_window, "setTitlebarAppearsTransparent:", !shows);
    _sendVoidInt(_window, "setTitleVisibility:", shows ? 0 : 1);
    for (final button in _standardButtons) {
      final view = _sendInt1(_window, "standardWindowButton:", button);
      if (view != 0) {
        _sendVoidBool(Pointer.fromAddress(view), "setHidden:", !shows);
      }
    }
  }

  static const _fullSizeContentView = 1 << 15;

  /// Close, minimize and zoom (`NSWindowButton`).
  static const _standardButtons = [0, 1, 2];
}

/// A point in Core Graphics, as AppKit passes it.
final class CGPoint extends Struct {
  /// The horizontal position.
  @Double()
  external double x;

  /// The vertical position.
  @Double()
  external double y;
}

/// A size in Core Graphics, as AppKit passes it.
final class CGSize extends Struct {
  /// The width.
  @Double()
  external double width;

  /// The height.
  @Double()
  external double height;
}

/// A rectangle in Core Graphics, as AppKit passes it.
final class CGRect extends Struct {
  /// The corner the rectangle starts at.
  external CGPoint origin;

  /// How wide and tall the rectangle is.
  external CGSize size;

  /// The same rectangle as a Flutter [Rect].
  Rect toRect() => Rect.fromLTWH(origin.x, origin.y, size.width, size.height);
}

extension on Rect {
  CGRect toCGRect() {
    final rect = Struct.create<CGRect>();
    rect.origin
      ..x = left
      ..y = top;
    rect.size
      ..width = width
      ..height = height;
    return rect;
  }
}

typedef _Id = Pointer<Void>;

final _process = DynamicLibrary.process();

final _class = _process
    .lookupFunction<_Id Function(Pointer<Utf8>), _Id Function(Pointer<Utf8>)>(
      "objc_getClass",
    )
    .withCString;

final _selector = _process
    .lookupFunction<_Id Function(Pointer<Utf8>), _Id Function(Pointer<Utf8>)>(
      "sel_registerName",
    )
    .withCString;

final _displayScreenSize =
    DynamicLibrary.open(
      "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
    ).lookupFunction<CGSize Function(Uint32), CGSize Function(int)>(
      "CGDisplayScreenSize",
    );

final _msgSend = _process.lookup<Void>("objc_msgSend");

/// On Intel Macs a method that returns a rectangle needs the variant that
/// returns structs through memory; on Apple silicon the plain one does both.
final _msgSendRect = Abi.current() == Abi.macosX64
    ? _process.lookup<Void>("objc_msgSend_stret")
    : _msgSend;

final _send0Fn = _msgSend
    .cast<NativeFunction<_Id Function(_Id, _Id)>>()
    .asFunction<_Id Function(_Id, _Id)>();
final _sendInt0Fn = _msgSend
    .cast<NativeFunction<Long Function(_Id, _Id)>>()
    .asFunction<int Function(_Id, _Id)>();
final _sendInt1Fn = _msgSend
    .cast<NativeFunction<Long Function(_Id, _Id, Long)>>()
    .asFunction<int Function(_Id, _Id, int)>();
final _sendDouble0Fn = _msgSend
    .cast<NativeFunction<Double Function(_Id, _Id)>>()
    .asFunction<double Function(_Id, _Id)>();
final _sendVoidIntFn = _msgSend
    .cast<NativeFunction<Void Function(_Id, _Id, Long)>>()
    .asFunction<void Function(_Id, _Id, int)>();
final _sendVoidBoolFn = _msgSend
    .cast<NativeFunction<Void Function(_Id, _Id, Bool)>>()
    .asFunction<void Function(_Id, _Id, bool)>();
final _sendRectFn = _msgSendRect
    .cast<NativeFunction<CGRect Function(_Id, _Id)>>()
    .asFunction<CGRect Function(_Id, _Id)>();
final _setFrame = _msgSend
    .cast<NativeFunction<Void Function(_Id, _Id, CGRect, Bool)>>()
    .asFunction<void Function(_Id, _Id, CGRect, bool)>();

_Id _send0(_Id receiver, String selector) =>
    _send0Fn(receiver, _selector(selector));
int _sendInt0(_Id receiver, String selector) =>
    _sendInt0Fn(receiver, _selector(selector));
int _sendInt1(_Id receiver, String selector, int argument) =>
    _sendInt1Fn(receiver, _selector(selector), argument);
double _sendDouble0(_Id receiver, String selector) =>
    _sendDouble0Fn(receiver, _selector(selector));
void _sendVoidInt(_Id receiver, String selector, int argument) =>
    _sendVoidIntFn(receiver, _selector(selector), argument);
void _sendVoidBool(_Id receiver, String selector, bool argument) =>
    _sendVoidBoolFn(receiver, _selector(selector), argument);
CGRect _sendRect(_Id receiver, String selector) =>
    _sendRectFn(receiver, _selector(selector));

/// An `NSString` holding [string], owned by the autorelease pool.
_Id _string(String string) => using(
  (arena) => _sendStringFn(
    _class("NSString"),
    _selector("stringWithUTF8String:"),
    string.toNativeUtf8(allocator: arena),
  ),
);

final _sendStringFn = _msgSend
    .cast<NativeFunction<_Id Function(_Id, _Id, Pointer<Utf8>)>>()
    .asFunction<_Id Function(_Id, _Id, Pointer<Utf8>)>();

String? _dartString(_Id string) {
  if (string == nullptr) return null;
  return _send0(string, "UTF8String").cast<Utf8>().toDartString();
}

extension on _Id Function(Pointer<Utf8>) {
  /// Calls this with [string] as a C string.
  _Id withCString(String string) =>
      using((arena) => this(string.toNativeUtf8(allocator: arena)));
}
