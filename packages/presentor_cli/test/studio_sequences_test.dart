@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";

import "package:test/test.dart";

import "studio_test_files.dart";

/// How many sequences are played, and which is the first: more with
/// `STUDIO_SEQUENCES=2000 dart test test/studio_sequences_test.dart`.
final _count = _asked("STUDIO_SEQUENCES") ?? 32;
final _first = _asked("STUDIO_SEQUENCES_FROM") ?? 0;

int? _asked(String name) => int.tryParse(Platform.environment[name] ?? "");

/// How many programs play them beside each other.
final int _players = (Platform.numberOfProcessors ~/ 2).clamp(1, 8);

/// What the sequences must come to for the test to say anything.
const _steps = [
  ...["edit", "remove", "prune", "second", "choose", "keep", "unseen"],
  ...["undo", "undo a choice", "redo", "merge", "stopped", "aborted"],
  ...["rebase", "pick", "several", "gone", "gesture", "asked"],
];

/// What only comes up in a longer run.
const _rare = ["moot", "redo a choice", "unfit", "undo a part"];

void main() {
  test("a version leaves the file only because someone chose about it, or "
      "because an undo or git brought back an earlier file", () async {
    final folder = Directory.systemTemp.createTempSync("studio_sequences");
    addTearDown(() => folder.deleteSync(recursive: true));
    final environment = buildPresentor(folder);
    final player = buildProgram("test/studio_sequences.dart", into: folder);
    final played = await Future.wait([
      for (var from = 0; from < _players; from++)
        Process.run(player, [
          "${_first + from}",
          "${(_count - from + _players - 1) ~/ _players}",
          "$_players",
        ], environment: environment),
    ]);
    final counts = <String, int>{};
    final broken = <String>[];
    var sequences = 0;
    for (final player in played) {
      expect(player.stderr, isEmpty, reason: "every sequence should play");
      for (final line in LineSplitter.split("${player.stdout}")) {
        final one = jsonDecode(line) as Map<String, Object?>;
        sequences++;
        if (one["broken"] case final String why) broken.add(why);
        final came = (one["counts"]! as Map).cast<String, int>();
        for (final MapEntry(key: step, value: times) in came.entries) {
          counts[step] = (counts[step] ?? 0) + times;
        }
      }
    }
    if (_count > 200) stdout.writeln("$sequences sequences: $counts");
    expect(sequences, _count, reason: "every sequence should be played");
    expect(
      broken.length,
      0,
      reason:
          "of $_count sequences, these should keep the rule:\n"
          "${broken.take(5).join("\n\n")}",
    );
    for (final step in [..._steps, if (_count >= 300) ..._rare]) {
      expect(
        counts[step] ?? 0,
        greaterThan(0),
        reason: "the sequences should come to: $step",
      );
    }
  }, timeout: const Timeout(Duration(hours: 1)));
}
