import "dart:async";

import "package:flutter/animation.dart";
import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  late Signals signals;
  late ScriptPlayer player;
  late List<(int, Object)> cues;

  final score = Signal.constant(9, debugLabel: "score");
  final music = Signal.constant("room", debugLabel: "music");
  final x = Signal.constant(0.0, debugLabel: "x");
  final y = Signal.constant(0.0, debugLabel: "y");
  final isOpen = Signal.constant(false, debugLabel: "isOpen");

  setUp(() {
    signals = Signals();
    player = ScriptPlayer(signals);
    cues = [];
    player.listen((event) {
      if (event case ScriptCueReached(:final at, :final payload)) {
        cues.add((at.inMilliseconds, payload));
      }
    });
  });
  tearDown(() => player.dispose());

  Script award() => act((tx) {
    final after = tx.read(score) + 1;
    tx.set(score, after);
    return wait(
      400.ms,
    ).at(0.5, [cue("bell"), if (after == 10) cue("fanfare")].sequence());
  });

  test("describing has no effect and playing decides at once", () {
    var decisions = 0;
    final script = act((tx) {
      decisions++;
      tx.update(score, (value) => value + 1);
      return nothing;
    });
    expect(decisions, 0, reason: "a description does nothing");
    final first = player.play(script);
    expect(signals.read(score), 10, reason: "play is synchronous");
    expect(first.status, ScriptStatus.finished, reason: "it took no time");
    player.play(script);
    expect(
      (decisions, signals.read(score)),
      (2, 11),
      reason: "a script can be played again",
    );
  });

  test("one large step crosses every moment in order and on time", () {
    player
      ..play([wait(100.ms), award(), cue("next"), wait(50.ms)].sequence())
      ..advance(2.seconds);
    expect(cues, [
      (300, "bell"),
      (300, "fanfare"),
      (500, "next"),
    ], reason: "a late frame must not shift or lose anything");
    expect(player.now, 2.seconds, reason: "the clock is where it was sent");
    expect(player.isActive, isFalse, reason: "nothing is left to do");
  });

  test(
    "plays overlap, and cancelling one leaves its writes and the others",
    () {
      final started = <ScriptHandle>[];
      for (final at in [0, 40, 80]) {
        player.advance(at.ms);
        started.add(player.play(award()));
      }
      player.advance(110.ms);
      started[1].cancel();
      player.advance(1.seconds);
      expect(signals.read(score), 12, reason: "all three points count");
      expect(cues, [
        (200, "bell"),
        (200, "fanfare"),
        (280, "bell"),
      ], reason: "the bell of the cut award never rings");
      expect(
        [for (final handle in started) handle.status],
        [ScriptStatus.finished, ScriptStatus.cancelled, ScriptStatus.finished],
        reason: "each play has its own outcome",
      );
    },
  );

  test("a cancel stamped at a mark's moment comes before the mark", () {
    final handle = player.play(award());
    final other = player.play([wait(200.ms), cue("other")].sequence());
    handle.cancel(at: 200.ms);
    expect(player.now, 200.ms, reason: "the player went up to the press");
    player.advance(1.seconds);
    expect(cues, [(200, "other")], reason: "only the cut play stays silent");
    expect(other.status, ScriptStatus.finished, reason: "the other plays on");
  });

  test("a sequence waits for its parallel branches and attachments", () {
    player
      ..play(
        [
          [wait(100.ms), x(1, 200.ms).at(1, wait(50.ms))].all(),
          cue("done"),
        ].sequence(),
      )
      ..advance(1.seconds);
    expect(cues, [(250, "done")], reason: "the join waits for the last part");
  });

  test("points at the ends ring too, and an open script has both", () {
    player
      ..play(
        waitUntil(
          (read) => read(isOpen),
        ).at(0, cue("asked")).at(1, cue("opened")),
      )
      ..advance(100.ms);
    expect(cues, [(0, "asked")], reason: "the start is known");
    signals.set(isOpen, true);
    expect(cues, [
      (0, "asked"),
      (100, "opened"),
    ], reason: "the completion is found when it happens");
  });

  test("equal moments keep their order, and equal cues are both told", () {
    player
      ..play([for (var i = 0; i < 3; i++) cue("bell"), cue("last")].all())
      ..play(wait(100.ms).at(0.5, cue("a")).at(0.5, cue("b")))
      ..advance(100.ms);
    expect(
      [for (final (_, name) in cues) name],
      ["bell", "bell", "bell", "last", "a", "b"],
      reason: "ties go in the order they were written",
    );
  });

  group("a tween", () {
    test("moves by its own time and ends exactly", () {
      player
        ..play(x(10, 100.ms, curve: Curves.linear))
        ..advance(25.ms);
      expect(signals.read(x), 2.5, reason: "a quarter of the way");
      expect(player.isAnimating, isTrue, reason: "every frame looks different");
      player.advance(1.seconds);
      expect(signals.read(x), 10, reason: "the end is exact");
      expect(player.isAnimating, isFalse, reason: "it came to rest");
    });

    test("is where it should be when a decision reads it", () {
      double? read;
      player
        ..play(x(10, 100.ms, curve: Curves.linear))
        ..play(
          [
            wait(50.ms),
            act((tx) {
              read = tx.read(x);
              return nothing;
            }),
          ].sequence(),
        )
        ..advance(1.seconds);
      expect(read, 5, reason: "at 50 ms, whatever the frame time");
    });

    test("is taken over from where it is and never writes again", () {
      player
        ..play(x(10, 100.ms, curve: Curves.linear).at(1, cue("old")))
        ..advance(50.ms)
        ..play(x(0, 100.ms, curve: Curves.linear))
        ..advance(75.ms);
      expect(signals.read(x), 3.75, reason: "it turned round at 5");
      player.advance(100.ms);
      expect(signals.read(x), 2.5, reason: "the old end must not be written");
      expect(cues, [(100, "old")], reason: "the old one keeps its timing");
    });

    test("yields to a decision that writes the signal", () {
      player
        ..play(x(10, 100.ms))
        ..advance(50.ms)
        ..play(
          act((tx) {
            tx.set(x, 42.0);
            return nothing;
          }),
        )
        ..advance(1.seconds);
      expect(signals.read(x), 42, reason: "the hand on the slider wins");
    });

    test("moves the types a signal can animate", () {
      final color = Signal.constant(const Color(0xFF000000));
      final count = Signal.constant(0);
      player.play(
        [
          color(const Color(0xFFFFFFFF), 100.ms, curve: Curves.linear),
          count(10, 100.ms, from: 4, curve: Curves.linear),
        ].all(),
      );
      expect(signals.read(count), 4, reason: "it starts where it was told");
      player.advance(50.ms);
      expect(signals.read(count), 7, reason: "whole numbers are rounded");
      expect(signals.read(color).r, closeTo(0.5, 0.01), reason: "half way");
    });
  });

  test("a tween that cannot be drawn stops only its own play", () {
    final before = player.play(x(1, 1.seconds, curve: Curves.linear));
    final broken = player.play(
      score(
        10,
        1.seconds,
        builder: (from, to) => ClosureTween(
          begin: from,
          end: to,
          closure: (_) => throw StateError("cannot be drawn"),
        ),
      ),
    );
    final after = player.play(y(1, 1.seconds, curve: Curves.linear));
    expect(
      () => player.advance(500.ms),
      throwsStateError,
      reason: "the owner hears of it",
    );
    expect(
      (signals.read(x), signals.read(y)),
      (0.5, 0.5),
      reason: "the moves beside it are drawn",
    );
    expect(
      (before.status, broken.status, after.status),
      (ScriptStatus.running, ScriptStatus.failed, ScriptStatus.running),
      reason: "only the broken one is over",
    );
    player.advance(1.seconds);
    expect(
      (signals.read(x), signals.read(y)),
      (1, 1),
      reason: "the others play to their end",
    );
  });

  group("a decision", () {
    test("reads one snapshot and publishes its writes together", () {
      final pairs = <(int, String)>[];
      signals.listen(
        score,
        (_, value) => pairs.add((value, signals.read(music))),
      );
      player.play(
        act((tx) {
          tx
            ..set(score, 20)
            ..update(score, (value) => value + 1)
            ..set(music, "solo");
          expect(tx.read(score), 9, reason: "reads show the start");
          return nothing;
        }),
      );
      expect(pairs, [(21, "solo")], reason: "no listener sees half of it");
    });

    test("that throws publishes nothing and stops only its own play", () {
      final other = player.play([wait(200.ms), cue("other")].sequence());
      final broken = player.play(
        [
          wait(100.ms),
          act((tx) {
            tx.set(score, 100);
            throw StateError("no such player");
          }),
          cue("never"),
        ].sequence().withBinding(music.bind((_) => "bound")),
      );
      expect(
        () => player.advance(500.ms),
        throwsStateError,
        reason: "the owner hears of it",
      );
      expect(player.now, 500.ms, reason: "the step was completed first");
      expect(
        (signals.read(score), signals.read(music)),
        (9, "room"),
        reason: "no write and no binding stays",
      );
      expect(
        (broken.status, broken.error is StateError),
        (ScriptStatus.failed, true),
        reason: "the handle says why",
      );
      expect(other.status, ScriptStatus.finished, reason: "others play on");
      expect(cues, [(200, "other")], reason: "nothing after the error runs");
    });

    test("throws from play when it goes wrong at once", () {
      expect(
        () => player.play(act((_) => throw ArgumentError("bad"))),
        throwsArgumentError,
        reason: "a button press should show its own error",
      );
    });

    test("cannot start a script beside itself or keep its transaction", () {
      late ScriptTransaction kept;
      expect(
        () => player.play(
          act((tx) {
            player.play(nothing);
            return nothing;
          }),
        ),
        throwsStateError,
        reason: "a hidden play has no owner",
      );
      player.play(
        act((tx) {
          kept = tx;
          return nothing;
        }),
      );
      expect(
        () => kept.set(score, 1),
        throwsStateError,
        reason: "a late answer has no authority",
      );
    });
  });

  group("a wait for a condition", () {
    test("costs no ticks and goes on when the signal is written", () {
      final changes = <bool>[];
      player
        ..addListener(() => changes.add(player.isActive))
        ..play(
          [
            waitUntil((read) => read(isOpen)),
            cue("open"),
            wait(100.ms),
          ].sequence(),
        );
      expect(player.isActive, isFalse, reason: "waiting needs no time");
      expect(player.runs, hasLength(1), reason: "but the play is not over");
      signals.set(isOpen, true);
      expect(cues, [(0, "open")], reason: "it follows the write at once");
      expect(player.isActive, isTrue, reason: "now time counts");
      expect(player.nextDue, 100.ms, reason: "and it says until when");
      expect(changes, [false, true], reason: "the owner is told both");
    });

    test("goes on when a binding makes it true, however that comes", () {
      final rule = isOpen.bind((_) => true);
      final cover = isOpen.bind((_) => false, priority: 1);
      final ways = <(String, void Function() Function())>[
        (
          "attached",
          () =>
              () => signals.attach(rule),
        ),
        (
          "resumed",
          () {
            final layer = signals.attach(rule)..suspend();
            return layer.resume;
          },
        ),
        (
          "suspended",
          () {
            signals.set(isOpen, true);
            return signals.attach(cover).suspend;
          },
        ),
        (
          "released",
          () {
            signals.set(isOpen, true);
            return signals.attach(cover).release;
          },
        ),
      ];
      for (final (name, prepare) in ways) {
        signals = Signals();
        final player = ScriptPlayer(signals);
        addTearDown(player.dispose);
        final open = prepare();
        final handle = player.play(waitUntil((read) => read(isOpen)));
        expect(
          handle.status,
          ScriptStatus.running,
          reason: "$name: it is not true yet",
        );
        open();
        expect(
          handle.status,
          ScriptStatus.finished,
          reason: "$name: it follows at once, without a tick",
        );
      }
    });

    test("gives up after its timeout", () {
      player
        ..play(
          [
            waitUntil((read) => read(isOpen), timeout: 300.ms),
            cue("on"),
          ].sequence(),
        )
        ..advance(1.seconds);
      expect(cues, [(300, "on")], reason: "an unattended film goes on");
    });

    test("sees what a decision beside it wrote, at that moment", () {
      player
        ..play([waitUntil((read) => read(score) > 9), cue("ten")].sequence())
        ..play([wait(100.ms), award()].sequence())
        ..advance(150.ms);
      expect(cues, [(100, "ten")], reason: "not at the end of the frame");
    });
  });

  group("a loop", () {
    test("runs its rounds without drift until it is cancelled", () {
      final handle = player.play([wait(33.ms), cue("tick")].sequence().loop());
      player.advance(330.ms);
      expect(cues, hasLength(10), reason: "ten rounds of 33 ms");
      expect(cues.last, (330, "tick"), reason: "each starts where one ended");
      handle.cancel();
      player.advance(1.seconds);
      expect(cues, hasLength(10), reason: "a cancelled loop is over");
      player
        ..play(cue("tock").loop(times: 3))
        ..advance(2.seconds);
      expect(cues, hasLength(13), reason: "a counted loop may take no time");
    });

    test("that takes no time is an error and not a hang", () {
      expect(
        () => player.play(cue("tick").loop()),
        throwsStateError,
        reason: "it would never let go",
      );
      expect(player.runs, isEmpty, reason: "the play is stopped");
    });
  });

  group("a binding", () {
    final theme = music.bind((read) => read(score) >= 10 ? "victory" : "quiz");

    test("holds for its scope and is gone however that ends", () {
      player.play(
        [wait(100.ms), award(), wait(100.ms)].sequence().withBinding(theme),
      );
      expect(signals.read(music), "quiz", reason: "the scope begins");
      player.advance(100.ms);
      expect(signals.read(music), "victory", reason: "it follows the score");
      player.advance(1.seconds);
      expect(signals.read(music), "room", reason: "the scope ended");

      final cut = player.play(
        act((tx) {
          tx.set(music, "next");
          return wait(1.seconds);
        }).withBinding(music.bind((_) => "solo")).withBinding(theme),
      );
      expect(signals.read(music), "solo", reason: "the inner scope wins");
      cut.cancel();
      expect(signals.read(music), "next", reason: "both uncover the new base");
    });

    test("of a newer play lies on top until that play ends", () {
      player
        ..play(
          [
            wait(50.ms),
            wait(1.seconds).withBinding(music.bind((_) => "stage")),
          ].sequence(),
        )
        ..play(wait(100.ms).withBinding(music.bind((_) => "presenter")))
        ..advance(60.ms);
      expect(signals.read(music), "presenter", reason: "the last asked wins");
      player.advance(100.ms);
      expect(signals.read(music), "stage", reason: "the older one shows again");
    });

    test("beside another on the same signal needs a priority", () {
      Script branches({required int priority}) => [
        wait(100.ms).withBinding(music.bind((_) => "a")),
        wait(100.ms).withBinding(music.bind((_) => "b", priority: priority)),
      ].all();
      expect(
        () => player.play(branches(priority: 0)),
        throwsStateError,
        reason: "neither branch is the inner one",
      );
      expect(signals.read(music), "room", reason: "the refused play is gone");
      player.play(branches(priority: 1));
      expect(signals.read(music), "b", reason: "the author chose");
    });
  });

  group("a key", () {
    test("lets a new play cut short the one before it", () {
      final first = player.play(award(), key: "cheer");
      player.advance(100.ms);
      final second = player.play(award(), key: "cheer");
      player.advance(1.seconds);
      expect(first.status, ScriptStatus.cancelled, reason: "it was replaced");
      expect(second.status, ScriptStatus.finished, reason: "it played out");
      expect(cues, [(300, "bell")], reason: "only the second one rings");
      expect(signals.read(score), 11, reason: "both points count");
    });

    test("inside a script replaces only that part", () {
      final outer = player.play(
        [wait(500.ms).keyed("cheer"), cue("after")].sequence(),
      );
      player
        ..advance(100.ms)
        ..play(wait(100.ms), key: "cheer");
      expect(cues, [(100, "after")], reason: "the sequence goes on");
      expect(outer.status, ScriptStatus.finished, reason: "and ends normally");
      expect(
        () => player.play(wait(1.ms).keyed("own"), key: "own"),
        throwsStateError,
        reason: "a script cannot replace what it is part of",
      );
    });

    test("ends a loop whose round it takes over", () {
      for (final (name, round) in [
        ("the whole round", x(1, 100.ms, from: 0).keyed("idle")),
        (
          "a step of the round",
          [wait(10.ms), x(1, 100.ms, from: 0).keyed("idle")].sequence(),
        ),
      ]) {
        final idle = player.play(round.loop());
        player.advance(player.now + 50.ms);
        final next = player.play(wait(1.seconds), key: "idle");
        player.advance(player.now + 500.ms);
        expect(
          next.status,
          ScriptStatus.running,
          reason: "the newest script under a key should play on ($name)",
        );
        expect(
          idle.status,
          ScriptStatus.cancelled,
          reason: "a loop that lost its key should not claim it back ($name)",
        );
        player.advance(player.now + 1.seconds);
      }
    });

    test("goes on in a loop whose branches replace each other", () {
      final handle = player.play(
        [
          wait(50.ms).keyed("cheer"),
          [wait(10.ms), wait(50.ms).keyed("cheer")].sequence(),
          cue("round"),
        ].all().loop(times: 3),
      );
      player.advance(1.seconds);
      expect(cues, hasLength(3), reason: "every round should be played");
      expect(
        handle.status,
        ScriptStatus.finished,
        reason: "a round may replace its own scripts",
      );
    });
  });

  test("a player without a record plays the same and cannot go back", () {
    final live = ScriptPlayer(signals, keepsRecord: false);
    addTearDown(live.dispose);
    final bells = <Object>[];
    live
      ..listen((event) {
        if (event case ScriptCueReached(:final payload)) bells.add(payload);
      })
      ..play(award())
      ..advance(50.ms)
      ..park().resume()
      ..advance(2.seconds)
      ..advance(3.seconds);
    expect(bells, [
      "bell",
      "fanfare",
    ], reason: "parking should not need the record");
    expect(signals.read(score), 10, reason: "the point should count once");
    expect(
      () => live.seek(100.ms),
      throwsStateError,
      reason: "there is no record to rebuild an earlier moment from",
    );
  });

  test("an event says what happened, where and when", () {
    final told = <String>[];
    player
      ..listen((event) => told.add("$event"))
      ..play([wait(120.ms), cue("bell").keyed("ring")].sequence())
      ..advance(200.ms);
    expect(told, [
      "ScriptStarted(#1 at 0:00:00.000000)",
      "ScriptStarted(#1/script/1 at 0:00:00.120000, key: ring)",
      "ScriptCueReached(#1/script/1/body at 0:00:00.120000, payload: bell)",
      "ScriptEnded(#1/script/1 at 0:00:00.120000, status: finished)",
      "ScriptEnded(#1 at 0:00:00.120000, status: finished)",
    ], reason: "a log of events should be readable");
  });

  test("a paused play holds its phase and its binding, others go on", () {
    final paused = player.play(
      x(
        10,
        100.ms,
        curve: Curves.linear,
      ).at(0.5, cue("half")).withBinding(music.bind((_) => "bound")),
    );
    player
      ..play([wait(60.ms), cue("other")].sequence())
      ..advance(20.ms);
    paused.pause();
    expect(paused.status, ScriptStatus.paused, reason: "the handle knows");
    player.advance(500.ms);
    expect(signals.read(x), 2, reason: "it stands still");
    expect(signals.read(music), "bound", reason: "a pause keeps the scope");
    expect(player.isActive, isFalse, reason: "a held play needs no ticks");
    paused.resume();
    player.advance(530.ms);
    expect(signals.read(x), 5, reason: "it goes on from its phase");
    expect(cues, [
      (60, "other"),
      (530, "half"),
    ], reason: "its marks moved with it");
    player.advance(580.ms);
    expect(paused.status, ScriptStatus.finished, reason: "after its full time");
  });

  test("a listener can play and cancel from within", () {
    late final ScriptHandle first;
    player.listen((event) {
      if (event case ScriptCueReached(payload: "go")) {
        player.play(cue("answer"));
        first.cancel();
      }
    });
    first = player.play([wait(100.ms), cue("go"), cue("too late")].sequence());
    player.advance(300.ms);
    expect(cues, [
      (100, "go"),
      (100, "answer"),
    ], reason: "it takes effect before the next step, at the same moment");
  });

  test("an error in a listener is reported and stops nothing", () {
    final reports = <Object>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => reports.add(details.exception);
    addTearDown(() => FlutterError.onError = report);
    player.listen((event) {
      if (event is ScriptCueReached) throw StateError("mixer");
    });
    final handle = player.play([cue("a"), cue("b")].sequence());
    expect(handle.status, ScriptStatus.finished, reason: "the script played");
    expect(reports, hasLength(2), reason: "both errors are reported");
  });

  test("events carry exact times, order and ids by scope", () {
    final events = <ScriptEvent>[];
    player.listen(events.add);
    final handle = player.play(
      [wait(100.ms), award().keyed("cheer")].sequence(),
      key: "round",
    );
    player.advance(1.seconds);
    expect(
      [for (final event in events) event.runtimeType],
      [
        ScriptStarted,
        ScriptStarted,
        ScriptDecided,
        ScriptPointReached,
        ScriptCueReached,
        ScriptCueReached,
        ScriptEnded,
        ScriptEnded,
      ],
      reason: "a recorder hears everything that happened",
    );
    final decided = events.whereType<ScriptDecided>().single;
    expect(
      (decided.at, decided.writes[score], decided.run),
      (100.ms, 10, handle.id),
      reason: "with its moment and its outcome",
    );
    final cheer = events[1].id;
    expect(
      events.whereType<ScriptCueReached>().every((it) => it.isWithin(cheer)),
      isTrue,
      reason: "a mixer can release what belongs to a scope",
    );
    expect(
      [for (final event in events) event.order],
      List.generate(events.length, (index) => index),
      reason: "ties are told apart",
    );
  });

  test("the future of a handle completes with how it ended", () async {
    final finished = player.play(wait(100.ms));
    final cancelled = player.play(wait(1.seconds));
    player.advance(100.ms);
    cancelled.cancel();
    expect(await Future.wait([finished.done, cancelled.done]), [
      ScriptStatus.finished,
      ScriptStatus.cancelled,
    ], reason: "a waiter never hangs on a cut");
  });

  test("disposing cancels everything and lets go of the signals", () {
    final own = ScriptPlayer(signals);
    final handle = own.play(
      [
        waitUntil((read) => read(isOpen)),
        x(1, 1.seconds),
      ].all().withBinding(music.bind((_) => "bound")),
    );
    own.dispose();
    expect(handle.status, ScriptStatus.cancelled, reason: "it was cut");
    expect(signals.read(music), "room", reason: "no binding stays behind");
    signals.set(isOpen, true);
    expect(
      () => own.play(nothing),
      throwsStateError,
      reason: "a disposed player plays nothing",
    );
    expect(
      () => player.advance(-1.ms),
      throwsArgumentError,
      reason: "time only goes back with a seek",
    );
    unawaited(handle.done);
  });
}
