import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:math";
import "dart:ui_web" as ui_web;

import "package:flutter/foundation.dart";
import "package:presentor/src/platform/browser.dart";
import "package:web/web.dart";

/// The tab the app runs in.
final BrowserTab browserTab = _WebTab();

/// Has Flutter leave the address of the page alone.
void leaveAddressAlone() => ui_web.urlStrategy = null;

@JS("BroadcastChannel")
external JSAny? get _broadcastChannel;

class _WebTab implements BrowserTab {
  _WebTab() {
    document.addEventListener(
      "fullscreenchange",
      ((Event _) => _fullscreen.value = document.fullscreenElement != null)
          .toJS,
    );
  }

  static const _presenter = "presenter";
  static const _link = "presentor.link";

  final _fullscreen = ValueNotifier(document.fullscreenElement != null);

  @override
  String get fragment {
    final hash = window.location.hash;
    if (hash.isEmpty) return "";
    try {
      return Uri.decodeComponent(hash.substring(1));
    } on ArgumentError {
      return "";
    }
  }

  @override
  void replaceFragment(String fragment) {
    if (fragment == this.fragment) return;
    final at = window.location;
    window.history.replaceState(
      window.history.state,
      "",
      "${at.pathname}${at.search}${fragment.isEmpty ? "" : "#$fragment"}",
    );
  }

  @override
  VoidCallback onFragment(VoidCallback listener) =>
      window._on("hashchange", listener);

  @override
  bool get canFullscreen =>
      document.getProperty<JSBoolean?>("fullscreenEnabled".toJS)?.toDart ??
      false;

  @override
  ValueListenable<bool> get fullscreen => _fullscreen;

  @override
  Future<void> setFullscreen({required bool on}) async {
    if (!canFullscreen || on == _fullscreen.value) return;
    final asked = on
        ? document.documentElement!.requestFullscreen(
            FullscreenOptions(navigationUI: "hide"),
          )
        : document.exitFullscreen();
    try {
      await asked.toDart;
    } on Object catch (error) {
      debugPrint("presentor: the browser kept its fullscreen: $error");
    }
  }

  @override
  bool get isTouchOnly =>
      window.matchMedia("(any-pointer: coarse)").matches &&
      !window.matchMedia("(any-pointer: fine)").matches;

  @override
  late final String linkId = _givenLink ?? _keptLink();

  static final String? _givenLink = Uri.tryParse(
    window.location.href,
  )?.queryParameters[_presenter];

  static String _keptLink() {
    final fresh = List.generate(
      4,
      (_) => Random.secure().nextInt(1 << 16).toRadixString(36),
    ).join();
    try {
      final storage = window.sessionStorage;
      final kept = storage.getItem(_link);
      if (kept != null) return kept;
      storage.setItem(_link, fresh);
    } on Object {
      return fresh;
    }
    return fresh;
  }

  @override
  bool get isPresenter => _givenLink != null;

  @override
  bool get canOpenPresenter =>
      _broadcastChannel.isDefinedAndNotNull && !isTouchOnly;

  /// Opens the tab in a turn of its own: Firefox handles other events of the
  /// page, frames included, before it returns from opening a window, which
  /// breaks a build that is still going on.
  @override
  void openPresenter({required int width, required int height}) {
    final at = Uri.parse(window.location.href);
    final page = at.replace(
      queryParameters: {...at.queryParameters, _presenter: linkId},
    );
    Timer.run(
      () => window.open(
        "$page",
        "_blank",
        "noopener,popup,width=$width,height=$height",
      ),
    );
  }

  @override
  void close() => window.close();

  @override
  TabChannel openChannel(String name) => _WebChannel(name);

  @override
  VoidCallback onLeave(VoidCallback listener) =>
      window._on("pagehide", listener);
}

class _WebChannel implements TabChannel {
  _WebChannel(String name) : _channel = BroadcastChannel(name) {
    _channel.onmessage = ((MessageEvent event) {
      if (event.data case final JSAny data when data.isA<JSString>()) {
        onMessage?.call((data as JSString).toDart);
      }
    }).toJS;
  }

  final BroadcastChannel _channel;

  @override
  void Function(String message)? onMessage;

  @override
  void send(String message) => _channel.postMessage(message.toJS);

  @override
  void close() {
    onMessage = null;
    _channel.close();
  }
}

extension on Window {
  VoidCallback _on(String event, VoidCallback listener) {
    final heard = ((Event _) => listener()).toJS;
    addEventListener(event, heard);
    return () => removeEventListener(event, heard);
  }
}
