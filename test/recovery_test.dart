import "dart:convert";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/src/platform/saved_files.dart";

final _score = Signal.constant(0, debugLabel: "score");
final _names = Signal.constant(const <String>[], debugLabel: "names");
final _glow = Signal.constant(0.0, debugLabel: "glow");

final _namesCodec = SavedCodec<List<String>>(
  version: 2,
  encode: (names) => names,
  decode: (json, version) => switch (json) {
    final String line when version == 1 => line.split(","),
    final List<Object?> names => names.cast<String>().toList(),
    _ => throw const FormatException("Not a list of names"),
  },
);

final _saved = [
  SavedSignal("score", _score),
  SavedSignal("names", _names, codec: _namesCodec),
];

Script _award([int points = 1]) => act((tx) {
  tx.update(_score, (score) => score + points);
  return cue("bell");
});

/// One start of the app, with everything the player told.
class _Show {
  _Show(
    String? folder, {
    String deck = "quiz",
    List<SavedSignal<Object?>>? saved,
  }) {
    player.listen(events.add);
    recovery = ScriptRecovery.restore(
      player,
      deck: deck,
      saved: saved ?? _saved,
      folder: folder,
    );
    addTearDown(close);
  }

  final signals = Signals();
  late final player = ScriptPlayer(signals);
  late final ScriptRecovery recovery;
  final events = <ScriptEvent>[];

  int get score => signals.read(_score);
  RecoveryProblem? get problem => recovery.problem.value;

  void close() {
    recovery.dispose();
    player.dispose();
  }
}

void main() {
  late Directory folder;
  late File file;

  setUp(() {
    folder = Directory.systemTemp.createTempSync("presentor_recovery");
    file = File("${folder.path}/${savedNameOf("quiz")}.json");
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Object? savedValue(String key) {
    final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final fields = json["fields"]! as Map<String, Object?>;
    return (fields[key] as Map<String, Object?>?)?["value"];
  }

  void writeFields(Map<String, Object?> fields, {String deck = "quiz"}) =>
      file.writeAsStringSync(
        jsonEncode({"format": 1, "deck": deck, "fields": fields}),
      );

  test("a talk goes on with its values after a restart, in silence", () {
    final before = _Show(folder.path);
    before.player
      ..play(_award(3))
      ..play(
        act((tx) {
          tx.set(_names, ["red", "blue"]);
          return nothing;
        }),
      );

    final after = _Show(folder.path);
    expect(after.score, 3, reason: "the score should survive the restart");
    expect(after.signals.read(_names), [
      "red",
      "blue",
    ], reason: "a value with a codec should survive the restart");
    expect(after.events, isEmpty, reason: "restoring should tell no events");
    expect(after.player.runs, isEmpty, reason: "nothing should play again");
    expect(after.problem, isNull, reason: "nothing should be wrong");
  });

  test("signals can be named right where they are restored", () {
    _Show start() => _Show(
      folder.path,
      saved: [
        SavedSignal("score", _score),
        SavedSignal("names", _names, codec: _namesCodec),
      ],
    );
    start().player.play(
      act((tx) {
        tx
          ..set(_score, 2)
          ..set(_names, ["red"]);
        return nothing;
      }),
    );
    final after = start();
    expect(after.problem, isNull, reason: "the codec should fit its signal");
    expect(after.score, 2, reason: "the plain value should come back");
    expect(after.signals.read(_names), [
      "red",
    ], reason: "the value with a codec should come back");
    after.close();

    writeFields({
      "score": {"version": 1, "value": "two"},
    });
    expect(
      start().problem?.isHolding,
      isTrue,
      reason: "a text should not fit a signal of a number",
    );
  });

  test("seeking to the start comes back to the restored values", () {
    _Show(folder.path).player.play(_award(3));

    final after = _Show(folder.path);
    after.player
      ..advance(1.seconds)
      ..play(_award())
      ..seek(Duration.zero);
    expect(after.score, 3, reason: "the restored score is where it started");
  });

  test("seeking and repeating the record save nothing", () {
    final show = _Show(folder.path);
    show.player
      ..play(_award())
      ..advance(1.seconds)
      ..play(_award())
      ..advance(2.seconds);
    file.deleteSync();

    show.player
      ..seek(500.ms)
      ..advance(2.seconds);
    expect(show.score, 2, reason: "the record should be repeated");
    expect(
      file.existsSync(),
      isFalse,
      reason: "neither the seek nor the repeat should save",
    );

    show.player
      ..play([wait(1.seconds), _award(5)].sequence())
      ..seek(4.seconds);
    expect(show.score, 7, reason: "the seek should decide past the record");
    expect(
      file.existsSync(),
      isFalse,
      reason: "a decision made during a seek should not save",
    );
  });

  test("a new course after seeking back saves its own values", () {
    final show = _Show(folder.path);
    show.player
      ..play(_award())
      ..advance(1.seconds)
      ..play(_award())
      ..seek(500.ms)
      ..play(_award(10));
    expect(savedValue("score"), 11, reason: "the dropped award is gone");
  });

  test("a binding on a saved signal is not saved", () {
    final show = _Show(folder.path);
    show.player
      ..play(wait(5.seconds).withBinding(_score.bind((_) => 99)))
      ..play(_award());
    expect(show.score, 99, reason: "the binding should cover the score");
    expect(savedValue("score"), 1, reason: "the score itself should be saved");
  });

  test("a decision about other signals saves nothing", () {
    _Show(folder.path).player.play(
      act((tx) {
        tx.set(_glow, 1.0);
        return _glow(0, 1.seconds);
      }),
    );
    expect(file.existsSync(), isFalse, reason: "no saved signal was written");
  });

  test("moving a saved signal with a tween is reported", () {
    final reported = <Object>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => reported.add(details.exception);
    try {
      _Show(folder.path).player.play(_score(5, 1.seconds));
    } finally {
      FlutterError.onError = report;
    }
    expect(
      reported.single,
      isStateError,
      reason: "the author should hear that a moving value cannot be saved",
    );
  });

  test("a corrected score is kept when coming back from a detour", () {
    final show = _Show(folder.path);
    show.player.play(_award());
    final parking = show.player.park();
    show.player.play(_award(4));
    parking.resume(keep: show.recovery.signals);
    expect(show.score, 5, reason: "the correction should outlive the detour");
    expect(savedValue("score"), 5, reason: "the file should agree");
  });

  test("an older version is handed to the codec", () {
    writeFields({
      "names": {"version": 1, "value": "red,blue"},
    });
    final show = _Show(folder.path);
    expect(show.signals.read(_names), [
      "red",
      "blue",
    ], reason: "the codec should read its older shape");
    expect(show.score, 0, reason: "a signal without a value keeps its own");
  });

  test("values without a signal stay in the file", () {
    writeFields({
      "removed": {"version": 7, "value": "still here"},
    });
    _Show(folder.path).player.play(_award());
    expect(
      savedValue("removed"),
      "still here",
      reason: "saving should not drop what another version of the talk saved",
    );
  });

  final unusable = <String, List<int>>{
    "cut off": utf8.encode('{"format": 1, "deck": "qu'),
    "not text": [0xff, 0xfe, 0x00, 0xc3],
    "empty": [],
    "from another talk": utf8.encode(
      '{"format": 1, "deck": "other", "fields": {}}',
    ),
    "in a newer format": utf8.encode(
      '{"format": 2, "deck": "quiz", "fields": {}}',
    ),
    "with a newer value": utf8.encode(
      '{"format": 1, "deck": "quiz", "fields": '
      '{"names": {"version": 3, "value": []}}}',
    ),
    "with one value that does not fit": utf8.encode(
      '{"format": 1, "deck": "quiz", "fields": '
      '{"score": {"version": 1, "value": 8}, '
      '"names": {"version": 2, "value": [1]}}}',
    ),
  };
  for (final MapEntry(key: name, value: bytes) in unusable.entries) {
    test("a file $name is left alone until starting fresh", () {
      file.writeAsBytesSync(bytes);
      final show = _Show(folder.path);
      expect(show.problem?.isHolding, isTrue, reason: "it should be told");
      expect(show.score, 0, reason: "no part of it should be restored");

      show.player.play(_award());
      expect(file.readAsBytesSync(), bytes, reason: "it should be untouched");

      final kept = show.recovery.startFresh();
      expect(
        File(kept!).readAsBytesSync(),
        bytes,
        reason: "the old file should be kept whole",
      );
      expect(savedValue("score"), 1, reason: "the present score is saved");
      expect(show.problem, isNull, reason: "the problem is solved");
      expect(_Show(folder.path).score, 1, reason: "the next start finds it");
    });
  }

  test("setting aside never replaces an earlier file", () {
    File("${file.path}.old").writeAsStringSync("earlier");
    file.writeAsStringSync("broken");
    final kept = _Show(folder.path).recovery.startFresh();
    expect(kept, "${file.path}.old2", reason: "it should take a free name");
    expect(
      File("${file.path}.old").readAsStringSync(),
      "earlier",
      reason: "the earlier file should stay",
    );
  });

  test("a second window does not overwrite the first", () {
    final first = _Show(folder.path);
    final second = _Show(folder.path);
    first.player.play(_award(3));
    second.player.play(_award(8));
    expect(second.problem?.isHolding, isTrue, reason: "it should be told");
    expect(savedValue("score"), 3, reason: "the first one's score stays");
  });

  test("a failed save keeps the file and the next one tries again", () {
    final odd = Signal.constant(0.0, debugLabel: "odd");
    final show = _Show(folder.path, saved: [SavedSignal("odd", odd)]);
    Script put(double value) => act((tx) {
      tx.set(odd, value);
      return nothing;
    });
    show.player
      ..play(put(1))
      ..play(put(double.nan));
    expect(show.problem?.isHolding, isFalse, reason: "it should be told");
    expect(savedValue("odd"), 1, reason: "the last good value should stay");

    show.player.play(put(2));
    expect(show.problem, isNull, reason: "saving should work again");
    expect(savedValue("odd"), 2, reason: "the new value should be saved");
  });

  test("a file that cannot be replaced leaves nothing behind", () {
    final show = _Show(folder.path);
    Directory(file.path).createSync();
    show.player.play(_award());
    expect(show.problem?.isHolding, isFalse, reason: "it should be told");
    expect(folder.listSync().map((entry) => entry.path), [
      file.path,
    ], reason: "no half written file should stay");
  });

  test("decks with alike names have files of their own", () {
    final slash = _Show(folder.path, deck: "a/b");
    final underscore = _Show(folder.path, deck: "a_b");
    slash.player.play(_award(1));
    underscore.player.play(_award(2));
    expect(
      [
        _Show(folder.path, deck: "a/b").score,
        _Show(folder.path, deck: "a_b").score,
      ],
      [1, 2],
      reason: "each deck should find its own score",
    );
  });

  test("nothing is saved after disposing or without a folder", () {
    final show = _Show(folder.path);
    show.recovery.dispose();
    show.player.play(_award());
    final rehearsal = _Show(null);
    rehearsal.player.play(_award());
    expect(folder.listSync(), isEmpty, reason: "no file should be made");
    expect(
      userRecoveryFolder,
      isNull,
      reason: "tests should never reach the folder of the user",
    );
  });

  test("a setup that cannot be restored safely is refused", () {
    void restore(List<SavedSignal<Object?>> saved, [ScriptPlayer? player]) =>
        ScriptRecovery.restore(
          player ?? ScriptPlayer(Signals()),
          deck: "quiz",
          saved: saved,
          folder: folder.path,
        );
    final derived = Signal.derived(
      (signals) => signals.read(_score) * 2,
      initialValue: 0,
    );
    expect(
      () => restore([SavedSignal("a", _score), SavedSignal("a", _glow)]),
      throwsArgumentError,
      reason: "one key cannot hold two signals",
    );
    expect(
      () => restore([SavedSignal("a", _score), SavedSignal("b", _score)]),
      throwsArgumentError,
      reason: "one signal cannot have two keys",
    );
    expect(
      () => restore([SavedSignal("double", derived)]),
      throwsArgumentError,
      reason: "a derived signal has nothing of its own to save",
    );
    expect(
      () => restore(_saved, ScriptPlayer(Signals())..play(wait(1.seconds))),
      throwsStateError,
      reason: "restoring under a playing script would break seeking",
    );
  });
}
