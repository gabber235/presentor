import "package:presentor/src/platform/browser.dart";

/// Not in a browser, so there is no tab.
BrowserTab? get browserTab => null;

/// There is no address.
void leaveAddressAlone() {}
