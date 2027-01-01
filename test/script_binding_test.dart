import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  late Signals signals;
  setUp(() => signals = Signals());

  final score = Signal.constant(9, debugLabel: "score");
  final music = Signal.constant("room", debugLabel: "music");
  final theme = music.bind((read) => read(score) >= 10 ? "victory" : "quiz");

  test("a layer follows its rule and uncovers the value underneath", () {
    final heard = <(String, String)>[];
    signals.listen(music, (before, after) => heard.add((before, after)));
    final layer = signals.attach(theme);
    expect(signals.read(music), "quiz", reason: "the rule holds at once");
    signals
      ..set(score, 10)
      ..set(score, 11)
      ..set(music, "dinner");
    expect(signals.read(music), "victory", reason: "the rule covers the write");
    layer.release();
    expect(signals.read(music), "dinner", reason: "the base shows again");
    expect(heard, [
      ("room", "quiz"),
      ("quiz", "victory"),
      ("victory", "dinner"),
    ], reason: "listeners hear only of what shows, once per change");
    layer.release();
    expect(
      signals.read(music),
      "dinner",
      reason: "releasing twice is harmless",
    );
  });

  test("the innermost of the newest owner shows, unless priority says", () {
    final outer = signals.attach(music.bind((_) => "outer"), owner: 1);
    final newer = signals.attach(music.bind((_) => "newer"), owner: 2);
    final inner = signals.attach(
      music.bind((_) => "inner"),
      owner: 1,
      depth: 5,
    );
    expect(signals.read(music), "newer", reason: "a newer owner lies on top");
    final urgent = signals.attach(
      music.bind((_) => "urgent", priority: 1),
      owner: 0,
    );
    expect(signals.read(music), "urgent", reason: "priority comes first");
    urgent.release();
    outer.release();
    expect(signals.read(music), "newer", reason: "others stay as they were");
    newer.suspend();
    expect(
      signals.read(music),
      "inner",
      reason: "a suspended layer is no layer",
    );
    newer.resume();
    expect(signals.read(music), "newer", reason: "it returns to its place");
    newer.release();
    inner.release();
    expect(signals.read(music), "room", reason: "all layers are gone");
  });

  test("layers, derived signals and layers on those stay in step", () {
    final loud = Signal<bool>.derived(
      (s) => s.read(music) == "victory",
      initialValue: false,
      debugLabel: "loud",
    );
    final volume = Signal.constant(0, debugLabel: "volume");
    final seen = <int>[];
    signals
      ..attach(theme)
      ..attach(volume.bind((read) => read(loud) ? 10 : 3))
      ..listen(volume, (_, value) => seen.add(value))
      ..set(score, 10);
    expect(
      signals.read(volume),
      10,
      reason: "a change runs through all of them",
    );
    signals.set(score, 12);
    expect(seen, [10], reason: "an unchanged result goes no further");
  });

  test("writes published together are never seen apart", () {
    final low = Signal.constant(0, debugLabel: "low");
    final high = Signal.constant(10, debugLabel: "high");
    final spans = <int>[];
    final span = Signal<int>.derived((s) {
      final from = s.read(low);
      final width = s.read(high) - from;
      spans.add(width);
      return width;
    }, initialValue: 0);
    signals.read(span);
    spans.clear();
    signals.publish({low: low.dataOf(100), high: high.dataOf(110)});
    expect(spans, [10], reason: "derived once, from both new values");
  });

  test("a publish that cannot be worked out changes nothing", () {
    final even = Signal<int>.derived((s) {
      final value = s.read(score);
      if (value.isOdd && value > 10) throw StateError("odd");
      return value;
    }, initialValue: 0);
    signals
      ..read(even)
      ..attach(theme);
    expect(
      () => signals.publish({
        music: music.dataOf("other"),
        score: score.dataOf(11),
      }),
      throwsStateError,
      reason: "the error reaches the writer",
    );
    expect(
      (signals.read(score), signals.read(even), signals.read(music)),
      (9, 9, "quiz"),
      reason: "every value is as before",
    );
    expect(
      signals.signalData(music).value,
      "room",
      reason: "also the one that lies covered",
    );
    signals.set(score, 12);
    expect(
      (signals.read(even), signals.read(music)),
      (12, "victory"),
      reason: "the registry still works afterwards",
    );
  });

  test("a rule that follows from itself is refused", () {
    final other = Signal.constant("loop", debugLabel: "other");
    expect(
      () => signals.attach(music.bind((read) => read(music))),
      throwsStateError,
      reason: "a rule cannot read its own target",
    );
    final layer = signals.attach(music.bind((read) => read(other)));
    expect(
      () => signals.attach(other.bind((read) => read(music))),
      throwsStateError,
      reason: "nor through another rule",
    );
    expect(signals.read(other), "loop", reason: "the refused rule is gone");
    final cover = signals.attach(music.bind((_) => "solo"), depth: 9);
    expect(
      () => signals.attach(other.bind((read) => read(music))),
      throwsStateError,
      reason: "a cycle that is covered now would show up later",
    );
    cover.release();
    layer.release();
    expect(signals.read(music), "room", reason: "everything can be released");
  });

  test("a switch of direction is no cycle", () {
    final flip = Signal.constant(false, debugLabel: "flip");
    late final Signal<int> b;
    final a = Signal<int>.derived(
      (s) => s.read(flip) ? 1 : s.read(b) + 1,
      initialValue: 0,
      debugLabel: "a",
    );
    b = Signal<int>.derived(
      (s) => s.read(flip) ? s.read(a) + 1 : 5,
      initialValue: 0,
      debugLabel: "b",
    );
    expect((signals.read(a), signals.read(b)), (6, 5), reason: "a follows b");
    signals.set(flip, true);
    expect((signals.read(a), signals.read(b)), (1, 2), reason: "b follows a");
  });

  test("taking a layer away succeeds even when a reader cannot follow", () {
    final reports = <Object>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => reports.add(details.exception);
    addTearDown(() => FlutterError.onError = report);
    final strict = Signal<String>.derived((s) {
      final value = s.read(music);
      if (value == "room") throw StateError("no theme");
      return value;
    }, initialValue: "");
    final layer = signals.attach(theme);
    signals.read(strict);
    layer.release();
    expect(signals.read(music), "room", reason: "the layer is really gone");
    expect(reports, hasLength(1), reason: "the reader's error is reported");
  });

  test("a batch tells of each signal once, and only if it changed", () {
    final heard = <(int, int)>[];
    signals
      ..listen(score, (before, after) => heard.add((before, after)))
      ..batch(() {
        signals
          ..set(score, 20)
          ..set(score, 30);
        expect(heard, isEmpty, reason: "nobody hears of it halfway");
        expect(signals.read(score), 30, reason: "reads are up to date");
      })
      ..batch(() {
        signals
          ..set(score, 1)
          ..set(score, 30);
      });
    expect(heard, [(9, 30)], reason: "only the difference counts");
  });

  group("a copy made under a layer", () {
    final doubled = Signal<int>.derived(
      (s) => s.read(score) * 2,
      initialValue: 0,
      debugLabel: "doubled",
    );
    setUp(() {
      signals
        ..set(score, 1)
        ..read(doubled)
        ..attach(score.bind((_) => 3));
      expect(signals.read(doubled), 6, reason: "it follows the layer");
    });

    test("holds what lies underneath, and what follows from that", () {
      final other = Signals()..patchAll(signals.clone());
      expect(
        (other.read(score), other.read(doubled)),
        (1, 2),
        reason: "a world without the layer has none of its effects",
      );
      expect(signals.read(doubled), 6, reason: "the original is left alone");
    });

    test("holds what was shown in a still", () {
      final other = Signals()..patchAll(signals.still());
      expect(
        (other.read(score), other.read(doubled)),
        (3, 6),
        reason: "a picture shows what was seen",
      );
    });
  });

  test("restoring a world keeps the layers and works them out for it", () {
    final loud = Signal<bool>.derived(
      (s) => s.read(music) == "victory",
      initialValue: false,
    );
    signals.set(score, 10);
    final layer = signals.attach(theme);
    expect(signals.read(loud), isTrue, reason: "derived from the layer");
    final world = signals.clone();
    layer.release();
    signals.patchAll(world);
    expect(
      (signals.read(music), signals.read(loud)),
      ("room", false),
      reason: "a world made under a layer must not bring its effects back",
    );
    signals
      ..attach(theme)
      ..patchAll(const {});
    expect(signals.read(music), "quiz", reason: "the rule holds for the reset");
  });
}
