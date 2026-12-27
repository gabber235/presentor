import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/browser.dart";
import "package:presentor/src/presentation/tab_link.dart";

/// How long the presenter view waits for the slides to come back before its
/// tab closes as they did. A page that reloads looks the same as one that is
/// closed, and opens slowly on a busy machine, while the presenter view holds
/// everything the slides go on with.
final _patience = 60.seconds;

/// Keeps what [states] gives the same in the tab of the slides and the tab
/// of the presenter view of the talk called [title], for as long as the
/// widget is there and [keys] stay the same. Calls [onPeer] when the other
/// tab is there and when it leaves. Does nothing outside a browser.
void useTabLink({
  required String title,
  required List<LinkedState> Function() states,
  required ValueChanged<bool> onPeer,
  required List<Object?> keys,
}) {
  final tab = browserTab;
  final told = useRef(onPeer)..value = onPeer;
  useEffect(() {
    if (tab == null || !(tab.isPresenter || tab.canOpenPresenter)) return null;
    Timer? waiting;
    final link = TabLink(
      tab.openChannel("presentor ${tab.linkId} $title"),
      isPresenter: tab.isPresenter,
      states: states(),
      onPeer: (there) {
        waiting?.cancel();
        if (tab.isPresenter && !there) waiting = Timer(_patience, tab.close);
        told.value(there);
      },
    );
    final stop = tab.onLeave(link.leave);
    return () {
      waiting?.cancel();
      stop();
      link.dispose();
    };
  }, [tab, title, ...keys]);
}

/// What a deck adds to the presenter's tools ([PresenterAction]): one that
/// is picked in the presenter tab is done where the slides are, and what it
/// changes comes back.
class LinkedActions extends LinkedState {
  /// Does the action with an id through [invoke] when the presenter tab asks
  /// for it.
  LinkedActions(this.invoke);

  /// Does the action with this id.
  void Function(String id) invoke;

  void Function(Object? change)? _tell;

  /// Whether the slides are there to do an action for this tab.
  bool hasSlides = false;

  @override
  String get name => "actions";

  @override
  bool get isWhole => false;

  @override
  bool get isRequest => true;

  @override
  Object? get snapshot => null;

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    _tell = tell;
    return () => _tell = null;
  }

  @override
  void apply(Object? change) => invoke(change! as String);

  @override
  void restore(Object? snapshot) {}

  /// Has the slides do the action [id], and says whether they are asked.
  bool ask(String id) {
    final tell = _tell;
    if (tell == null || !hasSlides) return false;
    tell(id);
    return true;
  }
}
