import "dart:ui" show FrameTiming;

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/render/pace.dart";

/// A card that needs [full] seconds for a picture as fine as the screen, of
/// which the part [fixed] does not depend on the dots.
class _Card {
  _Card({required this.full, this.fixed = 0, this.refreshes = 60});

  final pace = Pace();
  final double full;
  final double fixed;
  final double refreshes;

  /// How many times as long everything takes while something else also needs
  /// the card.
  double load = 1;

  /// The steps it has drawn in, each once until the next.
  final steps = <PaceStep>[];

  /// The seconds that have been played.
  double get seconds => _refresh / refreshes;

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
      if (steps.lastOrNull != pace.step) steps.add(pace.step);
      if (_refresh % pace.step.every != 0) continue;
      final now = _refresh / refreshes;
      _done.removeWhere((it) => it <= now);
      final tell = pace.asked(
        frame: _refresh.round(),
        isBehind: _done.length > 1,
      );
      if (_done.length >= _held) continue;
      final dots = pace.step.dots;
      final from = _done.isEmpty ? now : _done.last;
      _done.add(from + (fixed + (full - fixed) * dots * dots) * load);
      tell(Duration(microseconds: ((_done.last - now) * 1e6).round()));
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
      pace.asked(frame: ++_frame, isBehind: false)(Duration.zero);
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

  test("a step that is too much is not tried again", () {
    final card = _Card(full: .024, fixed: .003)
      ..open()
      ..play(3);
    final settled = card.pace.step;
    for (var move = 0; move < 270; move++) {
      card
        ..pace.rest()
        ..play(10);
    }
    expect(card.steps.skipWhile((it) => it != settled), [
      settled,
    ], reason: "The card has no time left for it in a talk of 45 minutes");
  });

  test("the picture is as fine as before once a load has gone", () {
    final card = _Card(full: .005)
      ..open()
      ..play(3)
      ..load = 12
      ..play(.5);
    expect(
      card.pace.step.dots,
      lessThan(.7),
      reason: "The load was far too much",
    );
    card
      ..load = 1
      ..steps.clear();
    for (var move = 0; move < 40; move++) {
      card
        ..play(5)
        ..pace.rest();
    }
    expect(card.pace.step, (every: 1, dots: 1), reason: "It has time again");
    for (var at = 1; at < card.steps.length; at++) {
      expect(
        card.steps[at].dots / card.steps[at].every,
        greaterThan(card.steps[at - 1].dots / card.steps[at - 1].every),
        reason: "It should only get finer, never go to and fro",
      );
    }
  });

  test("the picture gets finer again where nothing ever rests", () {
    final card = _Card(full: .009, fixed: .004)
      ..open()
      ..play(3)
      ..load = 4
      ..play(.5);
    final soft = card.pace.step;
    expect(soft.dots, lessThan(.9), reason: "The load was too much");
    card
      ..load = 1
      ..steps.clear()
      ..play(19);
    expect(card.steps, [soft], reason: "It should be sure of its time first");
    card.play(100);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It has time again");
    for (var at = 1; at < card.steps.length; at++) {
      expect(
        card.steps[at].dots / card.steps[at].every,
        greaterThan(card.steps[at - 1].dots / card.steps[at - 1].every),
        reason: "It should only get finer, never go to and fro",
      );
    }
  });

  test("a load that comes and goes in a move without end is hardly seen", () {
    final card = _Card(full: .012)
      ..open()
      ..play(1);
    var isBusy = false;
    while (card.seconds < 45 * 60) {
      isBusy = !isBusy;
      card
        ..load = isBusy ? 1.6 : 1
        ..play(isBusy ? 5 : 40);
    }
    expect(
      card.steps.skip(1).where((it) => it.dots == 1),
      hasLength(inInclusiveRange(1, 10)),
      reason: "It should try at most every 5 minutes: ${card.steps}",
    );
  });

  test("a load that comes back hardly changes the picture", () {
    final card = _Card(full: .012)
      ..open()
      ..play(1);
    var isBusy = false;
    while (card.seconds < 45 * 60) {
      isBusy = !isBusy;
      card
        ..load = isBusy ? 1.6 : 1
        ..play(isBusy ? 5 : 40)
        ..pace.rest();
    }
    final tries = card.steps.skip(1).where((it) => it.dots == 1);
    expect(
      tries,
      hasLength(inInclusiveRange(1, 10)),
      reason:
          "It should try 20 seconds and 3 minutes after it was too much, and "
          "then every 5: ${card.steps}",
    );
  });

  test("each size keeps its pace while both are shown", () {
    final pace = Pace();
    void small({bool isBehind = false}) => pace
      ..open(refreshes: 60, dots: 640 * 360)
      ..asked(frame: 1, isBehind: isBehind);
    void large({bool isBehind = false}) => pace
      ..open(refreshes: 60, dots: 1920 * 1080)
      ..asked(frame: 1, isBehind: isBehind);
    for (var frame = 0; frame < 3; frame++) {
      small();
      large(isBehind: true);
    }
    final softer = pace.step;
    expect(softer.dots, lessThan(1), reason: "The large one was too much");
    small();
    expect(pace.step.dots, 1, reason: "The small one never was");
    large();
    expect(pace.step, softer, reason: "The large one is still too much");
  });

  test("a picture that is late now and then does not keep it soft", () {
    final pace = Pace()..open(refreshes: 60, dots: 1920 * 1080);
    void play(int frames, {required bool Function(int frame) isLate}) {
      for (var frame = 0; frame < frames; frame++) {
        pace.asked(frame: frame, isBehind: isLate(frame))(3.ms);
      }
    }

    play(3, isLate: (_) => true);
    expect(pace.step.dots, lessThan(1), reason: "Three in a row are too many");
    play(60 * 60, isLate: (frame) => frame % 1000 == 999);
    expect(pace.step, (every: 1, dots: 1), reason: "The card has kept up");
  });

  test("the picture comes back in minutes however often the card was late", () {
    final pace = Pace()..open(refreshes: 60, dots: 1920 * 1080);
    double secondsUntilFine() {
      var frames = 0;
      for (; pace.step.dots < 1 && frames < 60 * 3600; frames++) {
        pace.asked(frame: frames, isBehind: false)(3.ms);
      }
      return frames / 60;
    }

    void burst() {
      for (var frame = 0; frame < 3; frame++) {
        pace.asked(frame: frame, isBehind: true);
      }
    }

    for (var times = 1; times <= 6; times++) {
      burst();
      expect(
        secondsUntilFine(),
        inInclusiveRange(19, 301),
        reason: "Burst $times should not leave the rest of the talk soft",
      );
    }
    for (var frame = 0; frame < 301 * 60; frame++) {
      pace.asked(frame: frame, isBehind: false)(3.ms);
    }
    burst();
    expect(
      secondsUntilFine(),
      lessThan(21),
      reason: "Five good minutes should make up for what was before",
    );
  });

  test("the time of the card goes to the size it was for", () {
    for (final comesLate in [false, true]) {
      final pace = Pace();
      void large() => pace.open(refreshes: 60, dots: 1920 * 1080);
      void small() => pace.open(refreshes: 60, dots: 640 * 360);
      for (var frame = 0; frame < 1300; frame++) {
        large();
        final ofLarge = pace.asked(frame: frame, isBehind: frame < 3);
        if (!comesLate) ofLarge(12.ms);
        small();
        final ofSmall = pace.asked(frame: frame, isBehind: false);
        if (comesLate) ofLarge(12.ms);
        ofSmall(3.ms);
      }
      small();
      expect(pace.step.dots, 1, reason: "The small one has time to spare");
      large();
      expect(
        pace.step.dots,
        lessThan(1),
        reason:
            "A finer large one takes over 16 ms, also when its time is told "
            "${comesLate ? "after" : "before"} the small one is asked for",
      );
    }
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

  test("a step that is too much is hardly tried where it only shows "
      "in late pictures", () {
    final engine = _WaitingEngine(full: .0195);
    final steps = <PaceStep>[];
    for (var move = 0; move < 270; move++) {
      engine
        ..play(10)
        ..pace.rest();
      if (steps.lastOrNull != engine.pace.step) steps.add(engine.pace.step);
    }
    expect(
      steps.where((it) => it.dots == 1).length,
      lessThanOrEqualTo(10),
      reason: "In 45 minutes, where nothing tells of the card's work",
    );
  });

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
