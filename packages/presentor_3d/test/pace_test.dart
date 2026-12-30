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
      pace.asked(isBehind: _done.length > 1);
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
      ..asked(isBehind: true)
      ..asked(isBehind: true);
    card.play(1);
    expect(card.pace.step, (every: 1, dots: 1), reason: "It was a hiccup");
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
