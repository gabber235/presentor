import "package:flutter/foundation.dart" show internal;
import "package:flutter/rendering.dart";

/// A render object that needs some frames before it shows what it should,
/// such as a picture that a graphics card works out bit by bit.
///
/// Whatever takes a still of a slide, such as an export, a thumbnail or a
/// test, waits until everything on it [isReady].
///
/// Such an object keeps asking for frames until it is ready. One that cannot
/// get ready says so on the slide and counts as ready, so nothing waits for
/// ever, and gives its [error], so an export does not take it for the slide.
abstract interface class GettingReady {
  /// Whether it shows now what it should, or that it cannot.
  bool get isReady;

  /// What it waits for while it is not ready, in words that follow "waiting
  /// for". Whoever waits only shows them, and goes by [stepsLeft].
  String get waitsFor;

  /// How many steps it still has to take until it is ready, such as frames, as
  /// far as it knows, and 0 once it is. Whoever waits tells something slow from
  /// something that hangs by it: only a number lower than every one before
  /// means that it came nearer.
  int get stepsLeft;

  /// Why it cannot show what it should, or null.
  Object? get error;
}

/// Looks for what still has to get ready. What does not show, such as what is
/// offstage or has no opacity, never has to.
extension ReadyTree on RenderObject {
  /// Whether this and everything in it shows what it should
  /// ([GettingReady.isReady]).
  bool get isAllReady => readyWait == null;

  /// What the first thing in it that is not ready waits for
  /// ([GettingReady.waitsFor]), or null when everything is ready.
  String? get readyWait => _unready.firstOrNull?.waitsFor;

  /// Everything in it that is not ready.
  List<GettingReady> get _unready {
    if (this case final GettingReady one when !one.isReady) return [one];
    final found = <GettingReady>[];
    _visitShown((child) => found.addAll(child._unready));
    return found;
  }

  /// Why this or something in it cannot show what it should
  /// ([GettingReady.error]), or null.
  Object? get readyError {
    if (this case GettingReady(:final error?)) return error;
    Object? found;
    _visitShown((child) => found ??= child.readyError);
    return found;
  }

  void _visitShown(RenderObjectVisitor visitor) => switch (this) {
    RenderOffstage(offstage: true) || RenderOpacity(opacity: 0) => null,
    RenderAnimatedOpacity(:final opacity) when opacity.value == 0 => null,
    RenderIndexedStack() => visitChildrenForSemantics(visitor),
    _ => visitChildren(visitor),
  };
}

/// Waits with patience until everything in [slide] is ready ([GettingReady]),
/// for whoever takes a still of it.
///
/// ```dart
/// final wait = ReadyWait(boundary);
/// while (wait.goesOn()) {
///   await WidgetsBinding.instance.endOfFrame;
/// }
/// ```
class ReadyWait {
  /// Waits for [slide] from now on.
  ReadyWait(this.slide, {this.limit = patience});

  /// How long it waits by itself. Without a graphics card a busy computer can
  /// work for over a minute on the first picture of a large 3D scene.
  static const patience = Duration(minutes: 5);

  /// What has to get ready.
  final RenderObject slide;

  /// How long nothing may come nearer ([GettingReady.stepsLeft]) before it
  /// counts as stuck.
  final Duration limit;

  final _since = Stopwatch()..start();

  /// The fewest steps each thing it waited for has had left.
  final _nearest = Map<GettingReady, int>.identity();

  /// Whether something is still not ready, so the still has to wait.
  ///
  /// Throws a [NotReady] when the still will never be right: something cannot
  /// show what it should, or came no further for [limit].
  bool goesOn() {
    final waiting = slide._unready;
    if (waiting.isEmpty) {
      if (slide.readyError case final error?) throw NotReady("$error");
      return false;
    }
    if (_isNearer(waiting)) _since.reset();
    if (_since.elapsed <= limit) return true;
    throw NotReady.stuck(limit, waiting.first.waitsFor);
  }

  bool _isNearer(List<GettingReady> waiting) {
    final left = Map<GettingReady, int>.identity()
      ..addEntries([
        for (final one in _nearest.keys) MapEntry(one, 0),
        for (final one in waiting) MapEntry(one, one.stepsLeft),
      ]);
    var isNearer = false;
    for (final MapEntry(key: one, value: steps) in left.entries) {
      if (_nearest[one] case final nearest? when steps >= nearest) continue;
      _nearest[one] = steps;
      isNearer = true;
    }
    return isNearer;
  }
}

/// Why a slide cannot be made into a still ([ReadyWait]).
class NotReady implements Exception {
  /// Creates the exception that says [reason], a sentence.
  const NotReady(this.reason);

  /// Nothing came nearer for [limit], while it waited for [waitsFor].
  @internal
  NotReady.stuck(Duration limit, String waitsFor)
    : reason =
          "No progress for ${limit._inWords}. "
          "Presentor was waiting for $waitsFor.";

  /// What is in the way.
  final String reason;

  @override
  String toString() => "The slide cannot be drawn: $reason";
}

extension on Duration {
  /// Whole minutes as minutes, anything else in seconds.
  String get _inWords {
    final isWhole = inMinutes > 0 && this == Duration(minutes: inMinutes);
    final (count, unit) = isWhole
        ? (inMinutes, "minute")
        : (inSeconds, "second");
    return "$count $unit${count == 1 ? "" : "s"}";
  }
}
