import "dart:ui" show FrameTiming;

import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/src/render/pace.dart";

/// A card that needs [full] seconds for a picture as fine as the screen, of
/// which the part [fixed] does not depend on the dots.
class _Card {
  _Card({required this.full, this.fixed = 0, this.refreshes = 60});

  final pace = Pace();
  final double full;
  final double fixed;
  final double refreshes;

  /// The engine gives a card no more pictures at once than this.
  static const _held = 3;

  double _refresh = 0;
  final _done = <double>[];

  /// The refreshes at which each picture could be shown.
  final came = <int>[];

  void open({double width = 1920, double height = 1080}) =>
      pace.open(refreshes: refreshes, dots: width * height);

  void play(double seconds) {
    final until = _refresh + (seconds * refreshes).round();
    for (; _refresh < until; _refresh++) {
      if (_refresh % pace.step.every != 0) continue;
      final now = _refresh / refreshes;
      _done.removeWhere((it) => it <= now);
      pace.asked(frame: _refresh.round(), isBehind: _done.length > 1);
      if (_done.length >= _held) continue;
      final dots = pace.step.dots;
      final from = _done.isEmpty ? now : _done.last;
      _done.add(from + fixed + (full - fixed) * dots * dots);
      came.add((_done.last * refreshes).ceil());
    }
  }

  /// The different times between the last [count] pictures, in refreshes.
  Set<int> gapsOfLast(int count) => {
    for (var at = came.length - count; at < came.length; at++)
      came[at] - came[at - 1],
  };
}

/// An engine that waits for the card itself before it goes on, so that no
/// pictures are ever seen waiting. A picture as fine as the screen takes it
/// [full] seconds.
class _WaitingEngine {
  _WaitingEngine({required this.full}) {
    pace.open(refreshes: 60, dots: 1920 * 1080);
  }

  final pace = Pace();
  final double full;

  /// It takes on a frame while it still works on this many less one.
  static const _held = 2;

  /// How often what frames took is told of, in frames.
  static const _told = 60;

  int _refresh = 0;
  int _frame = 0;
  double _free = 0;
  final _done = <double>[];
  final _timings = <FrameTiming>[];

  /// The refreshes at which nothing new was begun.
  final missed = <int>[];

  void play(double seconds, {Set<int> hiccups = const {}}) {
    final until = _refresh + (seconds * 60).round();
    for (; _refresh < until; _refresh++) {
      final now = _refresh / 60;
      _done.removeWhere((it) => it <= now);
      if (_done.length >= _held) {
        missed.add(_refresh);
        continue;
      }
      pace.asked(frame: ++_frame, isBehind: false);
      final dots = pace.step.dots;
      final from = _free > now ? _free : now;
      _free = from + (hiccups.contains(_frame) ? .05 : full * dots * dots);
      _done.add(_free);
      int micros(double at) => (at * 1e6).round();
      _timings.add(
        FrameTiming(
          vsyncStart: micros(now),
          buildStart: micros(now),
          buildFinish: micros(now + .001),
          rasterStart: micros(from),
          rasterFinish: micros(_free),
          rasterFinishWallTime: micros(_free),
          frameNumber: _frame,
        ),
      );
      if (_timings.length < _told) continue;
      pace.took(_timings.toList());
      _timings.clear();
    }
  }
}

void main() {
  test("a strong card draws every dot at every refresh", () {
    final card = _Card(full: .006)
      ..open()
      ..play(3);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It has room to spare");
    expect(card.gapsOfLast(120), {1}, reason: "Nothing is skipped");
  });

  test("a slow card at 60 gets a softer picture, still at every refresh", () {
    final card = _Card(full: .024, fixed: .003)
      ..open()
      ..play(3);
    expect(card.pace.step.every, 1, reason: "Half of 60 would show");
    expect(
      card.pace.step.dots,
      inInclusiveRange(.5, .8),
      reason: "Its picture is softer",
    );
    expect(card.gapsOfLast(120), {1}, reason: "It holds the pace");
  });

  for (final (full, name) in [(.0096, "1080p"), (.028, "Retina")]) {
    test("a laptop at 144 with a $name picture finds an even pace", () {
      final card = _Card(full: full, fixed: .0015, refreshes: 144);
      if (name == "Retina") {
        card.open(width: 3024, height: 1964);
      } else {
        card.open();
      }
      card.play(1);
      final settled = card.pace.step;
      card.play(4);
      expect(card.pace.step, settled, reason: "It found its pace in a second");
      expect(
        144 / settled.every,
        greaterThan(59),
        reason: "Nothing moves slower than on a screen of 60",
      );
      expect(settled.dots, greaterThan(.55), reason: "A slightly softer look");
      expect(card.gapsOfLast(200), {
        settled.every,
      }, reason: "All pictures are the same time apart");
    });
  }

  test("a strong card gets finer at every rest until it has every dot", () {
    final card = _Card(full: .012)..open(width: 3840, height: 2160);
    expect(
      card.pace.step.dots,
      lessThan(1),
      reason: "The first guess is careful",
    );
    for (var move = 0; move < 5; move++) {
      card
        ..play(1)
        ..pace.rest();
    }
    card.play(3);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It can hold that");
    expect(card.gapsOfLast(120), {1}, reason: "It does hold that");
  });

  test("a step that was too much is not tried again", () {
    final card = _Card(full: .024, fixed: .003)
      ..open()
      ..play(3);
    final settled = card.pace.step;
    card.pace.rest();
    expect(card.pace.step, settled, reason: "The step before failed already");
  });

  test("two late pictures change nothing", () {
    final card = _Card(full: .006)
      ..open()
      ..play(1);
    card.pace
      ..asked(frame: 1, isBehind: true)
      ..asked(frame: 2, isBehind: true);
    card.play(1);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It was a hiccup");
  });

  for (final full in [.0178, .0195]) {
    test("a card a little too slow for its pictures of $full s is seen to", () {
      final engine = _WaitingEngine(full: full)..play(4);
      expect(
        engine.missed,
        isNotEmpty,
        reason: "It began with a picture that is too much",
      );
      expect(engine.pace.step.every, 1, reason: "Half of 60 would show");
      expect(
        engine.pace.step.dots,
        inInclusiveRange(.8, .9),
        reason: "One step is enough",
      );
      engine.missed.clear();
      engine.play(5);
      expect(engine.missed, isEmpty, reason: "No picture is late any more");
    });
  }

  test("a card that just keeps up keeps every dot", () {
    final engine = _WaitingEngine(full: .0155)..play(6);
    expect(engine.pace.step, (every: 1, dots: 1), reason: "Nothing was late");
  });

  test("two long frames in a second change nothing", () {
    final engine = _WaitingEngine(full: .006)
      ..play(6, hiccups: {20, 45, 130, 155});
    expect(engine.missed, isNotEmpty, reason: "They were late");
    expect(engine.pace.step, (every: 1, dots: 1), reason: "The card is fine");
  });

  test("a very slow card ends at an even pace of its own", () {
    final card = _Card(full: .09, fixed: .008)
      ..open()
      ..play(5);
    expect(card.gapsOfLast(20), {
      card.pace.step.every,
    }, reason: "Slow, but even");
  });
}
