import "dart:convert";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/src/platform/browser.dart";

/// A part of a running presentation that the slides and the presenter view
/// have in common when each has a browser tab of its own.
///
/// Both tabs run the talk. Each tells the other what its presenter does, and
/// does the same itself, so a press in either tab moves both.
abstract class LinkedState {
  /// Creates a linked state.
  const LinkedState();

  /// What it is called between the tabs.
  String get name;

  /// Whether a change says all there is to know, so an older one that comes
  /// in late is dropped.
  bool get isWhole => true;

  /// Whether a change asks this tab to do something, instead of telling what
  /// the other tab has already. What doing it changes here is news there.
  bool get isRequest => false;

  /// All of it, for a tab that joins, as JSON.
  Object? get snapshot;

  /// Calls [tell] with what changed, as JSON, until the function that comes
  /// back is called.
  VoidCallback follow(void Function(Object? change) tell);

  /// Does here what the other tab told with [follow].
  void apply(Object? change);

  /// Takes over the [snapshot] of the other tab.
  void restore(Object? snapshot) => apply(snapshot);
}

/// Keeps [states] the same in two browser tabs that present one talk: the
/// slides, and the presenter view the tab of the slides opened.
///
/// A tab that starts says hello and takes over what the other tab holds.
/// Until then it has nothing to tell, and what it hears is in the answer. When
/// both tabs start, the slides are right. A tab says goodbye when its page
/// goes away. When both tabs change the same thing at the same moment, both
/// end up with the same one of the two.
class TabLink {
  /// Links [states] over [channel] and says hello. Calls [onPeer] when the
  /// other tab is there and when it leaves.
  TabLink(
    this._channel, {
    required this.isPresenter,
    required List<LinkedState> states,
    required this.onPeer,
  }) : _states = {for (final state in states) state.name: state} {
    assert(
      _states.length == states.length,
      "every linked state needs a name of its own",
    );
    _channel.onMessage = _hear;
    _following = [
      for (final state in states)
        state.follow((change) => _tell(state.name, change)),
    ];
    _send("hello");
  }

  final TabChannel _channel;

  /// Whether this tab shows the presenter view.
  final bool isPresenter;

  /// Told whether the other tab, the slides for the presenter view and the
  /// presenter view for the slides, is there.
  final ValueChanged<bool> onPeer;

  final Map<String, LinkedState> _states;
  late final List<VoidCallback> _following;
  final _id = Random().nextInt(1 << 30).toRadixString(36);
  final _latest = <String, (int, String)>{};
  int _count = 0;
  bool _applying = false;
  bool _joined = false;
  bool _hasPeer = false;

  void _send(String kind, [Map<String, Object?> state = const {}]) =>
      _channel.send(
        jsonEncode({
          "kind": kind,
          "from": _id,
          "presenter": isPresenter,
          "count": _count,
          "state": state,
        }),
      );

  void _tell(String name, Object? change) {
    if (_applying || !_joined) return;
    _count++;
    _latest[name] = (_count, _id);
    _send("change", {name: change});
  }

  void _hear(String message) {
    final told = jsonDecode(message) as Map<String, Object?>;
    final from = told["from"]! as String;
    final presenter = told["presenter"]! as bool;
    final count = told["count"]! as int;
    final state = told["state"]! as Map<String, Object?>;
    if (presenter == isPresenter) return;
    _count = max(_count, count);
    switch (told["kind"]) {
      case "hello" when isPresenter && !_joined:
        _send("hello");
      case "hello":
        _joined = true;
        _send("here", {
          for (final state in _states.values) state.name: state.snapshot,
        });
        _meet(true);
      case "here":
        if (!_joined) {
          _applyAll(state, (linked, value) => linked.restore(value));
          _joined = true;
        }
        _meet(true);
      case "change":
        if (!_joined) return;
        _applyAll({
          for (final MapEntry(key: name, :value) in state.entries)
            if (_isNews(name, (count, from))) name: value,
        }, (linked, value) => linked.apply(value));
      case "bye":
        _meet(false);
    }
  }

  void _meet(bool there) {
    if (_hasPeer == there) return;
    _hasPeer = there;
    onPeer(there);
  }

  bool _isNews(String name, (int, String) told) {
    if (!(_states[name]?.isWhole ?? false)) return true;
    final latest = _latest[name];
    if (latest != null) {
      final order = told.$1.compareTo(latest.$1);
      if (order < 0 || order == 0 && told.$2.compareTo(latest.$2) < 0) {
        return false;
      }
    }
    _latest[name] = told;
    return true;
  }

  void _applyAll(
    Map<String, Object?> state,
    void Function(LinkedState linked, Object? value) apply,
  ) {
    for (final MapEntry(key: name, :value) in state.entries) {
      final linked = _states[name];
      if (linked == null) continue;
      _applying = !linked.isRequest;
      try {
        apply(linked, value);
      } finally {
        _applying = false;
      }
    }
  }

  /// Tells the other tab that this page goes away. It may come back, such as
  /// after a reload.
  void leave() => _send("bye");

  /// Says goodbye and hangs up.
  void dispose() {
    for (final stop in _following) {
      stop();
    }
    leave();
    _channel.close();
  }
}
