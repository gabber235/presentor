import "dart:math";

import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  late Signals signals;
  late ScriptPlayer player;
  late List<ScriptEvent> events;

  final score = Signal.constant(9, debugLabel: "score");
  final music = Signal.constant("room", debugLabel: "music");
  final x = Signal.constant(0.0, debugLabel: "x");
  final isOpen = Signal.constant(false, debugLabel: "isOpen");

  setUp(() {
    signals = Signals();
    player = ScriptPlayer(signals);
    events = [];
    player.listen(events.add);
  });
  tearDown(() => player.dispose());

  List<(int, Object)> cues() => [
    for (final event in events)
      if (event case ScriptCueReached(:final at, :final payload))
        (at.inMilliseconds, payload),
  ];

  test("a seek restores a moment in silence without deciding again", () {
    var decisions = 0;
    var threshold = 10;
    final script = sequence(
      [
        wait(100.ms),
        act((tx) {
          decisions++;
          final after = tx.read(score) + 1;
          tx.set(score, after);
          return sequence([
            wait(200.ms),
            cue("bell"),
            if (after >= threshold) cue("fanfare"),
          ]);
        }),
        wait(100.ms),
      ],
    ).withBinding(music.bind((read) => read(score) >= 10 ? "victory" : "quiz"));
    final handle = player.play(script);
    player.advance(500.ms);
    events.clear();
    threshold = 20;

    player.seek(50.ms);
    expect(
      (signals.read(score), signals.read(music), handle.status),
      (9, "quiz", ScriptStatus.running),
      reason: "before the decision, within the scope",
    );
    player.seek(200.ms);
    expect(
      (signals.read(score), signals.read(music)),
      (10, "victory"),
      reason: "after the decision",
    );
    expect(
      events,
      everyElement(isA<ScriptSought>()),
      reason: "a seek performs nothing",
    );
    player.advance(300.ms);
    expect(cues(), [
      (300, "bell"),
      (300, "fanfare"),
    ], reason: "the old decision stands, and its cues play again");
    events.clear();
    player
      ..seek(100.ms)
      ..seek(300.ms)
      ..advance(500.ms);
    expect(cues(), isEmpty, reason: "a cue at the position has happened");
    expect(decisions, 1, reason: "replay uses what was chosen");
  });

  test("presses, cuts, pauses and tweens come back exactly", () {
    double at(Duration moment) {
      player.seek(moment);
      return signals.read(x);
    }

    final sweep = player.play(x.tween(100, 1.seconds, curve: Curves.linear));
    player
      ..advance(300.ms)
      ..play(sequence([wait(100.ms), cue("press")]))
      ..advance(350.ms);
    sweep.pause();
    player.advance(550.ms);
    sweep.resume();
    player
      ..advance(700.ms)
      ..play(x.tween(0, 100.ms, curve: Curves.linear))
      ..advance(750.ms);
    sweep.cancel();
    player.advance(1.seconds);

    expect(at(200.ms), 20, reason: "before the pause");
    expect(at(500.ms), 35, reason: "during the pause");
    expect(at(650.ms), 45, reason: "after the pause");
    expect(at(750.ms), 25, reason: "taken over halfway");
    expect(at(1.seconds), 0, reason: "at the end");
    events.clear();
    player
      ..seek(Duration.zero)
      ..advance(1.seconds);
    expect(cues(), [(400, "press")], reason: "the press plays again once");
    expect(
      events.skip(1).every((event) => event.isReplay),
      isTrue,
      reason: "a recorder can tell a repeat from news",
    );
  });

  test("a wait that was answered from outside is answered in the replay", () {
    player
      ..play(sequence([waitUntil((read) => read(isOpen)), cue("open")]))
      ..advance(400.ms);
    signals.set(isOpen, true);
    player.advance(500.ms);
    signals.set(isOpen, false);
    events.clear();
    player.seek(100.ms);
    expect(player.isActive, isTrue, reason: "the answer is still to come");
    player.advance(1.seconds);
    expect(cues(), [(400, "open")], reason: "at its recorded moment");
  });

  test("a press in the middle of the record starts a new course", () async {
    Script award() => act((tx) {
      tx.update(score, (value) => value + 1);
      return cue(tx.read(score) + 1);
    });
    player
      ..play(sequence([wait(200.ms), award()]))
      ..advance(300.ms);
    final dropped = player.play(award());
    player.advance(400.ms);
    expect(cues(), [(200, 10), (300, 11)], reason: "the first course");
    events.clear();
    player
      ..seek(100.ms)
      ..play(award());
    expect(player.isReplaying, isFalse, reason: "the old future is gone");
    player.advance(1.seconds);
    expect(cues(), [
      (100, 10),
      (200, 11),
    ], reason: "the award at 200 is decided anew, the one at 300 is gone");
    expect(dropped.status, ScriptStatus.cancelled, reason: "it never happened");
    expect(
      await dropped.done,
      ScriptStatus.finished,
      reason: "a waiter heard of the first end",
    );
  });

  test("seeking past the record decides on the way in silence", () {
    player
      ..play(
        sequence([
          wait(100.ms),
          act((tx) {
            tx.set(score, 50);
            return cue("bell");
          }),
          x.tween(1, 100.ms, curve: Curves.linear),
        ]),
      )
      ..seek(150.ms);
    expect(
      (signals.read(score), signals.read(x)),
      (50, 0.5),
      reason: "the picture is complete",
    );
    expect(cues(), isEmpty, reason: "a jump performs nothing");
    player.advance(1.seconds);
    expect(signals.read(x), 1, reason: "and it plays on from there");
  });

  test("a failure stays a failure and is not thrown twice", () {
    final handle = player.play(
      sequence([wait(100.ms), act((_) => throw StateError("broken"))]),
    );
    expect(() => player.advance(200.ms), throwsStateError, reason: "live");
    player.seek(50.ms);
    expect(handle.status, ScriptStatus.running, reason: "before the error");
    player.advance(200.ms);
    expect(handle.status, ScriptStatus.failed, reason: "it fails again");
  });

  test("subscribers hear one change for a whole seek", () {
    final heard = <(int, int)>[];
    player
      ..play(
        sequence([
          for (var i = 0; i < 5; i++) ...[
            wait(100.ms),
            act((tx) {
              tx.update(score, (value) => value + 1);
              return nothing;
            }),
          ],
        ]),
      )
      ..advance(1.seconds);
    signals.listen(score, (before, after) => heard.add((before, after)));
    player.seek(250.ms);
    expect(heard, [(14, 11)], reason: "the way there is not shown");
  });

  group("parking", () {
    test("keeps a visit while another plays, and returns to its phase", () {
      final visit = player.play(
        x
            .tween(100, 1.seconds, curve: Curves.linear)
            .at(0.5, cue("half"))
            .withBinding(music.bind((_) => "quiz")),
      );
      player.advance(400.ms);
      final parking = player.park();
      expect(signals.read(music), "room", reason: "its scope is lifted");
      expect(player.isActive, isFalse, reason: "nothing plays now");
      final review = player.play(x.tween(0, 100.ms));
      player.advance(2.seconds);
      expect(signals.read(x), 0, reason: "the review shows its own picture");
      expect(review.status, ScriptStatus.finished, reason: "it played");
      expect(cues(), isEmpty, reason: "the visit makes no sound");

      parking.resume();
      expect(
        (signals.read(x), signals.read(music), visit.status),
        (40, "quiz", ScriptStatus.running),
        reason: "the very frame that was left",
      );
      player.advance(2100.ms);
      expect(signals.read(x), 50, reason: "it moves on from there");
      expect(cues(), [(2100, "half")], reason: "its mark comes once");
      parking.resume();
      expect(signals.read(x), 50, reason: "one can return only once");
    });

    test("keeps corrections and what was told to go on", () {
      final fire = Signal.constant(0.0, debugLabel: "fire");
      final ambience = player.play(
        fire.tween(100, 1.seconds, curve: Curves.linear),
      );
      player
        ..play(
          act((tx) {
            tx.set(score, 20);
            return x.tween(100, 1.seconds, curve: Curves.linear);
          }),
        )
        ..advance(100.ms);
      final parking = player.park(except: [ambience]);
      player
        ..play(
          act((tx) {
            tx
              ..set(score, 19)
              ..set(x, 5.0);
            return nothing;
          }),
        )
        ..advance(500.ms);
      parking.resume(keep: [score]);
      expect(
        (signals.read(score), signals.read(x), signals.read(fire)),
        (19, 10, 50),
        reason: "the correction stays, the picture returns, the fire burned on",
      );
      player
        ..advance(700.ms)
        ..seek(300.ms);
      expect(
        (signals.read(x), signals.read(fire)),
        (5, 30),
        reason: "a detour can be sought into",
      );
      player.seek(600.ms);
      expect(
        (signals.read(score), signals.read(x), signals.read(fire)),
        (19, 20, 60),
        reason: "and past its return",
      );
    });

    test("nests, and can be given up", () {
      final first = player.play(x.tween(100, 1.seconds, curve: Curves.linear));
      player.advance(100.ms);
      final outer = player.park();
      final second = player.play(
        wait(1.seconds).withBinding(music.bind((_) => "review")),
      );
      player.advance(200.ms);
      final inner = player.park();
      expect(inner.runs, [second], reason: "a parked play is not parked twice");
      inner.resume();
      expect(
        (first.status, second.status, signals.read(music)),
        (ScriptStatus.paused, ScriptStatus.running, "review"),
        reason: "only the inner detour ended",
      );
      outer.discard();
      expect(first.status, ScriptStatus.cancelled, reason: "it was given up");
      expect(outer.isParked, isFalse, reason: "there is no way back");
    });
  });

  test("any seek gives the picture that playing gives", () {
    final random = Random(7);
    Script part(int depth) {
      final length = (10 + random.nextInt(190)).ms;
      return switch (depth == 0 ? random.nextInt(4) : random.nextInt(9)) {
        0 => wait(length),
        1 => x.tween(random.nextDouble() * 100, length),
        2 => cue(random.nextInt(100)),
        3 => act((tx) {
          final before = tx.read(score);
          tx.set(score, before + 1);
          return before.isEven ? x.tween(before * 1.0, 50.ms) : wait(30.ms);
        }),
        4 => sequence([for (var i = 0; i < 3; i++) part(depth - 1)]),
        5 => parallel([for (var i = 0; i < 3; i++) part(depth - 1)]),
        6 => wait(length).at(random.nextDouble(), part(depth - 1)),
        7 => part(depth - 1).keyed("key$depth"),
        _ => sequence([part(depth - 1), wait(5.ms)]).loop(times: 2),
      };
    }

    for (var round = 0; round < 25; round++) {
      final signals = Signals();
      final player = ScriptPlayer(signals);
      final told = <(int, Duration, String, Type)>[];
      player.listen(
        (event) =>
            told.add((event.order, event.at, event.id, event.runtimeType)),
      );
      final handles = <ScriptHandle>[];
      final pictures = <(Duration, int, double, List<String>)>[];
      (Duration, int, double, List<String>) picture() => (
        player.now,
        signals.read(score),
        signals.read(x),
        [for (final handle in handles) handle.status.name],
      );

      ScriptParking? parking;
      for (var step = 0; step < 30; step++) {
        final handle = handles.isEmpty
            ? null
            : handles[random.nextInt(handles.length)];
        switch (random.nextInt(8)) {
          case 0 || 1 || 2:
            handles.add(player.play(part(3)));
          case 3:
            handle?.cancel();
          case 4:
            handle?.pause();
          case 5:
            handle?.resume();
          case 6:
            if (parking case final open?) {
              open.resume();
              parking = null;
            } else {
              parking = player.park();
            }
        }
        player.advance(player.now + (1 + random.nextInt(60)).ms);
        pictures.add(picture());
        player.advance(player.now + 1.ms);
      }
      final firstTold = [...told];
      final end = player.now;
      for (var i = 0; i < 20; i++) {
        final index = random.nextInt(pictures.length);
        final expected = pictures[index];
        player.seek(expected.$1);
        final (now, points, place, statuses) = picture();
        expect(
          (now, points),
          (expected.$1, expected.$2),
          reason: "round $round, picture $index",
        );
        expect(
          place,
          closeTo(expected.$3, 1e-9),
          reason: "round $round, picture $index: x",
        );
        expect(
          statuses.take(expected.$4.length),
          expected.$4,
          reason: "round $round, picture $index: plays",
        );
      }
      player.seek(Duration.zero);
      told.clear();
      player.advance(end);
      final first = told.firstOrNull?.$1 ?? 0;
      expect(told, [
        for (final event in firstTold)
          if (event.$1 >= first && event.$2 <= end) event,
      ], reason: "round $round: one long step tells the same events");
      player.dispose();
    }
  });
}
