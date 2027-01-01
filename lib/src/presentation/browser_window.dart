import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/presenting.dart";

/// Shows the slides on the whole screen from a browser, which knows one
/// screen and has no say over the presenter tab.
class BrowserPresenting extends Presenting {
  BrowserPresenting._(this.tab) {
    tab.fullscreen.addListener(notifyListeners);
  }

  /// The one that fills the screen with [tab].
  factory BrowserPresenting.of(BrowserTab tab) =>
      _made[tab] ??= BrowserPresenting._(tab);

  static final _made = Expando<BrowserPresenting>();

  /// The tab that shows the slides.
  final BrowserTab tab;

  @override
  int get screenCount => 1;

  @override
  bool get isFullscreen => tab.fullscreen.value;

  @override
  bool get onTwoScreens => false;

  @override
  Future<void> enter() => tab.setFullscreen(on: true);

  @override
  Future<bool> exit() async {
    if (!isFullscreen) return false;
    await tab.setFullscreen(on: false);
    return true;
  }

  @override
  Future<void> swap() async {}

  @override
  void presenterChanged(Object? presenter) {}
}

/// A [SideWindow] in a browser: the window is a tab of its own that opens
/// the same page.
///
/// The tab of the slides keeps showing them and opens that tab. There the
/// same page shows the side window alone. When it is not there after
/// [patience], the browser kept it shut.
class BrowserSideWindow extends State<SideWindow> {
  /// The state for a page in [tab].
  BrowserSideWindow(this.tab);

  /// The tab this page is in.
  final BrowserTab tab;

  /// How long the page of the side window may take to open.
  static final patience = 20.seconds;

  Timer? _waiting;

  @override
  void initState() {
    super.initState();
    if (widget.window != null) _opened();
  }

  @override
  void didUpdateWidget(SideWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window == null && widget.window != null) _opened();
    if (widget.window == null) _waiting?.cancel();
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }

  void _opened() {
    if (tab.isPresenter || _isOpen) return;
    final Size(:width, :height) = widget.size;
    tab.openPresenter(width: width.round(), height: height.round());
    _waiting?.cancel();
    _waiting = Timer(patience, () {
      if (!_isOpen) widget.onCloseRequested();
    });
  }

  bool get _isOpen => widget.openElsewhere?.value ?? false;

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    if (!tab.isPresenter || window == null) return widget.child;
    return Title(
      title: widget.title,
      color: Theme.of(context).colorScheme.primary,
      child: window,
    );
  }
}
