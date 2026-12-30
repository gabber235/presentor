import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/src/render/pace.dart";

/// A card that needs [full] seconds for a picture as fine as the screen, of
/// which the part [fixed] does not depend on the dots.
class _Card {
  _Card(this.pace, {required this.full, this.fixed = 0, this.refreshes = 60});

  final Pace pace;
  final double full;
  final double fixed;
  final double refreshes;

  double _refresh = 0;
  double _free = 0;

  /// The refreshes at which a new picture could be asked for, and whether it
  /// was in time for the next.
  final came = <({double at, bool isLate})>[];

  void open({double width = 1920, double height = 1080}) =>
      pace.open(refreshes: refreshes, dots: width * height);

  void play(double seconds) {
    final until = _refresh + (seconds * refreshes).round();
    for (; _refresh < until; _refresh++) {
      final (:every, :dots) = pace.step;
      if (_refresh % every != 0) continue;
      final now = _refresh / refreshes;
      final isLate = _free > now;
      pace.asked(isBehind: isLate);
      came.add((at: now, isLate: isLate));
      if (isLate) continue;
      final work = fixed + (full - fixed) * dots * dots;
      _free = now + work;
      pace.took(work);
    }
  }

  /// The times between the pictures of the last [count], in refreshes.
  Set<int> gapsOfLast(int count) {
    final shown = [
      for (final it in came)
        if (!it.isLate) it.at,
    ];
    final last = shown.sublist(max(0, shown.length - count));
    return {
      for (var at = 1; at < last.length; at++)
        ((last[at] - last[at - 1]) * refreshes).round(),
    };
  }
}

void main() {
  test("a strong card draws every dot at every refresh", () {
    final card = _Card(Pace(), full: .006)
      ..open()
      ..play(3);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It has room to spare");
    expect(card.gapsOfLast(120), {1}, reason: "Nothing is skipped");
  });

  test("a slow card at 60 gets a softer picture, still at every refresh", () {
    final card = _Card(Pace(), full: .024, fixed: .003)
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
    test("a laptop at 144 with a $name picture never alternates", () {
      final card = _Card(Pace(), full: full, fixed: .0015, refreshes: 144);
      if (name == "Retina") {
        card.open(width: 3024, height: 1964);
      } else {
        card.open();
      }
      card.play(1);
      final settled = card.pace.step;
      card.play(4);
      expect(card.pace.step, settled, reason: "It found its pace at once");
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

  test("only rest makes the picture finer again, and it then stays", () {
    final card = _Card(Pace(), full: .004)
      ..open(width: 3840, height: 2160)
      ..play(3);
    final first = card.pace.step;
    expect(first.dots, lessThan(1), reason: "The first guess is careful");
    card.pace.rest();
    expect(card.pace.step, (
      every: 1,
      dots: 1,
    ), reason: "The card turned out to be fast");
    card.play(3);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It holds that");
  });

  test("one late picture changes nothing", () {
    final card = _Card(Pace(), full: .006)
      ..open()
      ..play(1);
    card.pace.asked(isBehind: true);
    card.play(1);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It was a hiccup");
  });

  test("a very slow card ends at an even pace of its own", () {
    final card = _Card(Pace(), full: .09, fixed: .008)
      ..open()
      ..play(5);
    expect(card.gapsOfLast(20), {
      card.pace.step.every,
    }, reason: "Slow, but even");
  });
}
