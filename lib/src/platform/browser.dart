import "package:flutter/foundation.dart";
import "package:presentor/src/platform/browser_none.dart"
    if (dart.library.js_interop) "package:presentor/src/platform/browser_web.dart"
    as platform;

/// The browser tab the app runs in, or null when it is not in a browser.
BrowserTab? get browserTab => debugBrowserTab ?? platform.browserTab;

/// Has Flutter leave the address of the page to the presentation, which gives
/// every slide its own. Call it before the app runs.
void leaveAddressAlone() => platform.leaveAddressAlone();

/// Stands in for [browserTab] in a test.
@visibleForTesting
BrowserTab? debugBrowserTab;

/// What a presentation asks of the browser tab it runs in: its address, its
/// screen, and the tab beside it that shows the presenter view.
abstract interface class BrowserTab {
  /// The [fragment] in [hash], a `#` and what follows it, or nothing when it
  /// is not written the way an address is.
  static String fragmentIn(String hash) {
    if (hash.isEmpty) return "";
    try {
      return Uri.decodeComponent(hash.substring(1));
    } on ArgumentError {
      return "";
    } on FormatException {
      return "";
    }
  }

  /// What the address has after its `#`, without that sign.
  String get fragment;

  /// Changes the [fragment] without adding a step to the tab's history.
  void replaceFragment(String fragment);

  /// Calls [listener] when someone follows a link to another [fragment] of
  /// this page or types one, until the function that comes back is called.
  VoidCallback onFragment(VoidCallback listener);

  /// Whether the browser lets a page fill the screen. A phone from Apple
  /// does not.
  bool get canFullscreen;

  /// Tells when the page starts or stops filling the screen.
  ValueListenable<bool> get fullscreen;

  /// Fills the screen with the page, or stops doing so.
  Future<void> setFullscreen({required bool on});

  /// Whether pointing happens with a finger alone, as on a phone.
  bool get isTouchOnly;

  /// What the tabs of one presentation have in common: kept when the tab is
  /// reloaded, and handed to the presenter tab it opens.
  String get linkId;

  /// Whether another tab opened this one to show the presenter view.
  bool get isPresenter;

  /// Whether this browser can keep a presenter tab in step.
  bool get canOpenPresenter;

  /// Opens this page again to show the presenter view, in a window that can
  /// go to another screen. The page there says hello on the line between the
  /// tabs, unless the browser kept the window shut.
  void openPresenter({required int width, required int height});

  /// Closes this tab, which only works for one that a page opened.
  void close();

  /// Opens the line called [name] to the tabs of this browser that have it
  /// open too.
  TabChannel openChannel(String name);

  /// Calls [listener] when the page goes away, until the function that comes
  /// back is called.
  VoidCallback onLeave(VoidCallback listener);
}

/// A line between the tabs of one browser: what one sends, every other tab
/// hears, in the order it was sent.
abstract interface class TabChannel {
  /// Hears what the other tabs send.
  void Function(String message)? onMessage;

  /// Sends [message] to the other tabs.
  void send(String message);

  /// Hangs up.
  void close();
}
