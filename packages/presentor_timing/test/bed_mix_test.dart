import "dart:math";

import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

BedSource _source(String name, Duration length, {bool inLibrary = false}) =>
    BedSource(
      StudioSound(
        hash: name.codeUnits
            .map((unit) => unit.toRadixString(16))
            .join()
            .padRight(64, "0"),
        name: name,
        format: "wav",
        length: length,
      ),
      inLibrary: inLibrary,
    );

BedSelection _loop(
  String name, {
  Duration? length,
  BedReturn returns = BedReturn.playsOn,
}) => BedSelection(
  name,
  BedProgram.loop(_source(name, length ?? 10.seconds)),
  fade: 2.seconds,
  returns: returns,
);

/// Everything heard at [at]: where each file is and how loud it is.
Map<String, (Duration, double)> _heard(Iterable<BedLane> lanes, Duration at) =>
    {
      for (final mix in lanes.mixFrom(at, until: at + 1.ms))
        if (mix.delay == Duration.zero)
          mix.placed.sound.name: (mix.seek, mix.startsAt),
    };

double _power(Iterable<BedLane> lanes, Duration at) =>
    _heard(lanes, at).values.fold(0, (sum, heard) => sum + heard.$2 * heard.$2);

void main() {
  group("a shuffle", () {
    List<int> order(int tracks, int seed, int rounds) {
      final program = BedProgram.shuffle([
        for (var index = 0; index < tracks; index++)
          _source("t$index", (index + 1).seconds),
      ], seed: seed);
      return [
        for (var round = 0; round < rounds; round++)
          program.layersOf(round).single,
      ];
    }

    test("never plays a track twice in a row, also between two bags", () {
      for (final tracks in [2, 3, 4, 7]) {
        for (var seed = 0; seed < 40; seed++) {
          final played = order(tracks, seed, tracks * 30);
          for (var index = 1; index < played.length; index++) {
            expect(
              played[index],
              isNot(played[index - 1]),
              reason: "round $index of seed $seed should be another track",
            );
          }
          for (var bag = 0; bag < 30; bag++) {
            expect(
              played.skip(bag * tracks).take(tracks).toSet(),
              hasLength(tracks),
              reason: "bag $bag of seed $seed should hold every track",
            );
          }
        }
      }
    });

    test("keeps one order per seed and repeats the only track", () {
      expect(
        order(5, 7, 50),
        order(5, 7, 50),
        reason: "one seed should give one order",
      );
      expect(
        order(5, 7, 50),
        isNot(order(5, 8, 50)),
        reason: "another seed should give another order",
      );
      expect(order(1, 7, 3), [
        0,
        0,
        0,
      ], reason: "a shuffle of one track can only repeat it");
    });
  });

  test("a program finds the round of any moment", () {
    final program = BedProgram.playlist([
      _source("a", 4.seconds),
      _source("b", 6.seconds),
    ], overlap: 1.seconds);

    expect(
      [for (var round = 0; round < 4; round++) program.startOf(round)],
      [0.seconds, 3.seconds, 8.seconds, 11.seconds],
      reason: "each round should start an overlap before the last one ends",
    );
    for (final (at, round) in [(0, 0), (2999, 0), (3000, 1), (12000, 3)]) {
      expect(
        program.roundAt(at.ms),
        round,
        reason: "round $round should be the last to start by ${at}ms",
      );
    }
  });

  test("rounds that overlap stay as loud as one", () {
    final lane = BedLane("ambience")
      ..select(
        BedSelection(
          "fire",
          BedProgram.loop(_source("fire", 4.seconds), overlap: 1.seconds),
          fade: Duration.zero,
        ),
        at: Duration.zero,
      );
    for (var at = 3000; at < 4000; at += 50) {
      final power = lane
          .partsIn(at.ms, (at + 1).ms)
          .map((part) => pow(part.levelAt(at.ms), 2))
          .fold<double>(0, (sum, power) => sum + power);
      expect(power, closeTo(1, 1e-9), reason: "the seam should not dip");
    }
  });

  test("a lane leaves the others alone and music comes back in place", () {
    final fire = BedLane("ambience")..select(_loop("fire"), at: Duration.zero);
    final music = BedLane("music")
      ..select(_loop("calm", length: 60.seconds), at: Duration.zero)
      ..select(_loop("song", length: 60.seconds), at: 5.seconds)
      ..select(_loop("calm", length: 60.seconds), at: 20.seconds);

    expect(_heard([fire, music], 12.seconds), {
      "fire": (2.seconds, 1.0),
      "song": (7.seconds, 1.0),
    }, reason: "the fire should burn on under the other music");
    expect(_heard([music], 25.seconds), {
      "calm": (25.seconds, 1.0),
    }, reason: "the first piece should be where it would have been");
  });

  test("a bed goes on where it left or from its start when asked to", () {
    Duration placeOf(BedReturn returns) {
      final lane = BedLane("music");
      final calm = _loop("calm", length: 60.seconds, returns: returns);
      lane
        ..select(calm, at: Duration.zero)
        ..select(null, at: 5.seconds)
        ..select(calm, at: 20.seconds);
      return _heard([lane], 25.seconds)["calm"]!.$1;
    }

    expect(
      placeOf(BedReturn.holds),
      12.seconds,
      reason: "it should go on from the end of its fade",
    );
    expect(
      placeOf(BedReturn.restarts),
      5.seconds,
      reason: "it should start over",
    );
  });

  test("switches in the middle of a fade neither jump nor dip", () {
    final lane = BedLane("music")
      ..select(_loop("a"), at: Duration.zero)
      ..select(_loop("b"), at: 5000.ms)
      ..select(_loop("c"), at: 5700.ms)
      ..select(_loop("b"), at: 6100.ms)
      ..select(_loop("d"), at: 6600.ms);

    var before = _heard([lane], 4999.ms);
    for (var at = 5000; at < 9000; at++) {
      final now = _heard([lane], at.ms);
      expect(
        _power([lane], at.ms),
        closeTo(1, 1e-6),
        reason: "the lane should stay as loud at ${at}ms",
      );
      for (final name in {...before.keys, ...now.keys}) {
        final step = (now[name]?.$2 ?? 0) - (before[name]?.$2 ?? 0);
        expect(
          step.abs(),
          lessThan(.03),
          reason: "$name should not jump at ${at}ms",
        );
      }
      before = now;
    }
    expect(before.keys, ["d"], reason: "only the last choice should be left");
  });

  test("a mix from inside a run sounds as the run did there", () {
    final lane = BedLane("music")
      ..select(_loop("a"), at: Duration.zero)
      ..select(_loop("b"), at: 5000.ms)
      ..duck(.25, at: 5300.ms, over: 120.ms)
      ..select(_loop("a"), at: 5700.ms)
      ..duck(1, at: 6000.ms, over: 400.ms)
      ..hear(heard: false, at: 12.seconds, over: 250.ms);

    final whole = [lane].mixFrom(Duration.zero, until: 14.seconds);
    for (var from = 100; from < 13000; from += 370) {
      final part = [lane].mixFrom(from.ms, until: 14.seconds);
      for (var at = from; at < 13900; at += 130) {
        List<(String, int, double)> heard(List<ClipMix> mixes, int from) => [
          for (final mix in mixes)
            if (mix.delay <= (at - from).ms &&
                (at - from).ms < mix.delay + mix.plays)
              (
                mix.placed.sound.name,
                (mix.seek + (at - from).ms - mix.delay).inMilliseconds,
                mix.levelAt((at - from).ms - mix.delay),
              ),
        ]..sort((a, b) => a.$1.compareTo(b.$1));

        final (was, now) = (heard(whole, 0), heard(part, from));
        expect(
          [for (final (name, place, _) in now) (name, place)],
          [for (final (name, place, _) in was) (name, place)],
          reason: "a seek to ${from}ms should hold the same files at ${at}ms",
        );
        for (var index = 0; index < now.length; index++) {
          expect(
            now[index].$3,
            closeTo(was[index].$3, .01),
            reason: "a seek to ${from}ms should be as loud at ${at}ms",
          );
        }
      }
    }
  });

  test("stems share one sample and keep it as their levels change", () {
    final lane = BedLane("music")
      ..select(
        BedSelection(
          "quiz",
          BedProgram.together([
            _source("calm", 8.seconds),
            _source("tense", 6.seconds),
          ]),
          fade: Duration.zero,
        ),
        at: 1.seconds,
        levels: [1, 0],
      )
      ..level(1, 1, at: 3.seconds, over: 1.seconds)
      ..level(1, 0, at: 3500.ms, over: 1.seconds);

    expect(_heard([lane], 3500.ms), {
      "calm": (2500.ms, 1.0),
      "tense": (2500.ms, .5),
    }, reason: "both stems should be at the same place");
    expect(
      _heard([lane], 4000.ms)["tense"]!.$2,
      closeTo(.25, 1e-9),
      reason: "a change of mind should go on from the level there",
    );
    expect(_heard([lane], 10.seconds), {
      "calm": (1.seconds, 1.0),
      "tense": (1.seconds, 0.0),
    }, reason: "the next round should start both again");
  });

  test("a sound of the library is found there", () {
    const folders = AudioFolders(talk: "talk", library: "sounds");
    expect(
      folders.pathOf(
        _source("fire", 1.seconds, inLibrary: true).placedAt(Duration.zero),
      ),
      startsWith("sounds/audio/"),
      reason: "a library track should play the library's file",
    );
    expect(
      folders.pathOf(_source("fire", 1.seconds).placedAt(Duration.zero)),
      startsWith("talk/audio/"),
      reason: "a talk's track should play the talk's file",
    );
  });

  test("a level that changes at once still takes long enough not to click", () {
    final line = LevelLine(1)..turn(0, at: 1.seconds, over: Duration.zero);
    expect(
      line.levelAt(1.seconds + 4.ms),
      closeTo(.5, 1e-9),
      reason: "a cut should be a short release",
    );
  });
}
