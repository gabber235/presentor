import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/script.dart";

/// A message from outside, such as a vote from a phone, on its way to a
/// [LiveInput].
@immutable
class LiveEvent<T> {
  /// Creates the message [id] that carries [value] for [scope].
  const LiveEvent(this.id, this.value, {this.scope});

  /// What the sender calls this message. A retry of the same message has the
  /// same id; two equal votes are two messages, with an id each.
  final String id;

  /// What the message is about, such as the round a vote was cast in. It has
  /// to equal [LiveInput.scope].
  final Object? scope;

  /// What it says.
  final T value;

  @override
  String toString() => "LiveEvent($id, $value, scope: $scope)";
}

/// What a [LiveInput] did with a message.
@immutable
sealed class LiveReceipt {
  const LiveReceipt();

  /// Whether the message counts, now or because it already did, so its
  /// sender can stop retrying.
  bool get isReceived => switch (this) {
    LiveAccepted() || LiveDuplicate() => true,
    LiveRefused() || LiveFailed() => false,
  };
}

/// The message was taken and its script plays.
final class LiveAccepted extends LiveReceipt {
  /// Creates the receipt of a message that plays as [handle].
  const LiveAccepted(this.handle);

  /// The play it started, to cancel or to wait for.
  final ScriptHandle handle;
}

/// The message was taken before under the same id, so nothing was played.
final class LiveDuplicate extends LiveReceipt {
  /// Creates the receipt of a retry.
  const LiveDuplicate();
}

/// The message was not taken, and nothing changed.
final class LiveRefused extends LiveReceipt {
  /// Creates the receipt of a message refused for [reason].
  const LiveRefused(this.reason, {this.detail});

  /// Why it was refused.
  final LiveRefusal reason;

  /// What [LiveInput.refuse] said about it, for [LiveRefusal.invalid].
  final String? detail;
}

/// The script of the message threw. The error is reported to [FlutterError].
final class LiveFailed extends LiveReceipt {
  /// Creates the receipt of a message that failed with [error].
  const LiveFailed(this.error);

  /// What was thrown.
  final Object error;
}

/// Why a [LiveInput] refused a message.
enum LiveRefusal {
  /// The input was disposed, such as a vote after its round.
  closed,

  /// The message is about another scope, such as an earlier round.
  otherScope,

  /// [LiveInput.refuse] gave a reason against it.
  invalid,

  /// Its id was used before for a message that says something else.
  conflict,
}

/// Turns input from outside the scripts into scripts on a [ScriptPlayer],
/// one per message that counts.
///
/// A widget hands over what the presenter does with [add]. Messages that can
/// arrive late or twice, such as those of a web service, come in through
/// [send] or [listen] with an id and a scope: a retry is played once, and a
/// message for another scope is refused. Each message is handled at once, in
/// the order it arrives, at the player's present position. What happens is
/// up to [script], so input, buttons and scripted demonstrations can share
/// the same scripts.
///
/// Make one input for each time its messages may count, such as one round of
/// votes, and [dispose] it when that is over. It remembers the ids it took
/// until it is garbage collected, so a scope is also what bounds its memory.
///
/// ```dart
/// final votes = LiveInput<Vote>(
///   player: presentor.scripts,
///   scope: "round 3",
///   refuse: (vote, read) =>
///       read(options).contains(vote.option) ? null : "No such option",
///   script: (vote) => act((tx) {
///     tx.update(tally, (tally) => tally.plus(vote));
///     return nothing;
///   }),
/// )..listen(service.messages.map(decodeVote));
/// ```
class LiveInput<T> {
  /// Creates an open input that plays what [script] makes of a message on
  /// [player].
  LiveInput({
    required this.player,
    required this.script,
    this.refuse,
    this.scope,
  });

  /// What plays the scripts.
  final ScriptPlayer player;

  /// Makes the script that carries out a message.
  final Script Function(T value) script;

  /// Says why a message is not acceptable, given the present values, or null
  /// when it is.
  ///
  /// It is asked before [script] and must change nothing. A message that
  /// arrives while the player is busy plays a moment later, so a script
  /// that relies on a value checks it again in its `act`.
  final String? Function(T value, SignalReader read)? refuse;

  /// What messages have to be about ([LiveEvent.scope]).
  final Object? scope;

  final _received = <String, T>{};
  final _subscriptions = <StreamSubscription<LiveEvent<T>>>{};
  bool _isOpen = true;

  /// Whether messages can still count.
  bool get isOpen => _isOpen;

  /// Takes [value] from a control in this app, which cannot arrive late or
  /// twice, so every call counts.
  LiveReceipt add(T value) {
    if (!_isOpen) return const LiveRefused(LiveRefusal.closed);
    return _refusalOf(value) ?? _play(value);
  }

  /// Takes [event], unless it was taken before or cannot count.
  ///
  /// A refused message is not remembered, so its sender may try again. One
  /// that started playing is, even when its script failed: part of it may
  /// have happened, and a retry must not do that part twice.
  LiveReceipt send(LiveEvent<T> event) {
    if (!_isOpen) return const LiveRefused(LiveRefusal.closed);
    if (event.scope != scope) return const LiveRefused(LiveRefusal.otherScope);
    if (_received.containsKey(event.id)) {
      return _received[event.id] == event.value
          ? const LiveDuplicate()
          : const LiveRefused(LiveRefusal.conflict);
    }
    return _refusalOf(event.value) ?? _play(event.value, id: event.id);
  }

  /// Takes every event of [events] as [send] does, until the input is
  /// disposed, and tells [onReceipt] what became of each.
  ///
  /// An error of the stream, such as a message that `map` could not decode,
  /// goes to [onError], or to [FlutterError] without one, and the input goes
  /// on with the next event.
  void listen(
    Stream<LiveEvent<T>> events, {
    void Function(LiveEvent<T> event, LiveReceipt receipt)? onReceipt,
    void Function(Object error, StackTrace stack)? onError,
  }) {
    if (!_isOpen) throw StateError("This input is disposed");
    late final StreamSubscription<LiveEvent<T>> subscription;
    subscription = events.listen(
      (event) {
        final receipt = send(event);
        onReceipt?.call(event, receipt);
      },
      onError:
          onError ??
          (Object error, StackTrace stack) =>
              _report(error, stack, "while listening for live input"),
      onDone: () => _subscriptions.remove(subscription),
    );
    _subscriptions.add(subscription);
  }

  /// Stops listening and refuses whatever still arrives.
  ///
  /// What was taken stays taken: its scripts play on. Cancel the handle of a
  /// [LiveAccepted] to cut one short.
  void dispose() {
    _isOpen = false;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  LiveRefused? _refusalOf(T value) {
    final detail = refuse?.call(value, player.signals.read);
    if (detail == null) return null;
    return LiveRefused(LiveRefusal.invalid, detail: detail);
  }

  LiveReceipt _play(T value, {String? id}) {
    try {
      final script = this.script(value);
      if (id != null) _received[id] = value;
      return LiveAccepted(player.play(script));
    } on Object catch (error, stack) {
      _report(error, stack, "while playing live input");
      return LiveFailed(error);
    }
  }

  static void _report(Object error, StackTrace stack, String what) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: "presentor",
          context: ErrorDescription(what),
        ),
      );
}
