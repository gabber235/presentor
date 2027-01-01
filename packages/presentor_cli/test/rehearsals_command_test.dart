import "dart:async";
import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/rehearsals_command.dart";
import "package:test/test.dart";

import "studio_test_files.dart";

void main() {
  test("the report names each step by the key of its stage", () {
    final folder = Directory.systemTemp.createTempSync("rehearsals");
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File("${folder.path}/rehearsals.json")
      ..writeAsStringSync(
        jsonEncode({
          "runs": [
            {
              "started": "2026-12-01T20:00:00.000",
              "seconds": {"Launch/liftoff": 42},
            },
          ],
          "plan": {
            "steps": [
              {
                "key": "Launch/liftoff",
                "slide": 0,
                "stage": 0,
                "plannedSeconds": 40,
                "firstNote": "Up it goes.",
              },
            ],
          },
        }),
      );
    final printed = <String>[];
    runZoned(
      () => reportRehearsals(file, talk: "launch"),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => printed.add(line),
      ),
    );
    expect(
      printed,
      contains(
        "| 1 | 1 Launch/liftoff | Up it goes. | 0:40 | 0:42 | +0:02 |  |",
      ),
      reason: "A step is reported under the key of its stage, as recorded",
    );
  });

  group("a file that does not read", () {
    late File file;
    setUp(() {
      final folder = Directory.systemTemp.createTempSync("rehearsals");
      addTearDown(() => folder.deleteSync(recursive: true));
      file = File("${folder.path}/rehearsals.json");
    });

    ({List<String> out, List<String> err}) reported() {
      final printed = (out: <String>[], err: <String>[]);
      runZoned(
        () => IOOverrides.runZoned(
          () => reportRehearsals(file, talk: "launch"),
          stderr: () => CapturedStdout(printed.err),
        ),
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => printed.out.add(line),
        ),
      );
      return printed;
    }

    test("keeps the runs that read and names the one that does not", () {
      file.writeAsStringSync(
        jsonEncode({
          "runs": [
            {"started": "2026-12-01T20:00:00.000"},
            {
              "started": "2026-12-02T20:00:00.000",
              "seconds": {"Launch/liftoff": 42},
            },
          ],
          "plan": {
            "steps": [
              {"key": "Launch/liftoff", "slide": 0, "stage": 0},
            ],
          },
        }),
      );
      final (:out, :err) = reported();
      expect(
        out.join("\n"),
        contains("0:42"),
        reason: "one broken run should not cost the others",
      );
      expect(
        err.join(),
        allOf(contains("run 1"), contains("2026-12-01"), contains(file.path)),
        reason: "the presenter should know which run is left out",
      );
      expect(
        err.join(),
        endsWith("\n"),
        reason: "what follows should start on a line of its own",
      );
    });

    for (final endless in ["1e999", "-1e999", "1e305"]) {
      test("keeps the other runs when a step of one took $endless", () {
        file.writeAsStringSync("""
{
  "runs": [
    {"started": "2026-12-01T20:00:00.000", "seconds": {"Launch/gone": $endless}},
    {"started": "2026-12-02T20:00:00.000", "seconds": {"Launch/liftoff": 42}}
  ],
  "plan": {"steps": [{"key": "Launch/liftoff", "slide": 0, "stage": 0}]}
}
""");
        final (:out, :err) = reported();
        expect(
          out.join("\n"),
          allOf(contains("Rehearsals: 1,"), contains("0:42")),
          reason: "one time that cannot be should not cost the whole report",
        );
        expect(
          err.join(),
          allOf(contains("run 1"), contains("2026-12-01")),
          reason: "the presenter should know which run is left out",
        );
      });
    }

    test("reports without a planned time that cannot be", () {
      file.writeAsStringSync("""
{
  "runs": [
    {"started": "2026-12-02T20:00:00.000", "seconds": {"Launch/liftoff": 42}}
  ],
  "plan": {
    "totalSeconds": 1e999,
    "steps": [
      {"key": "Launch/liftoff", "slide": 0, "stage": 0, "plannedSeconds": 1e999}
    ]
  }
}
""");
      final (:out, :err) = reported();
      expect(
        out.join("\n"),
        allOf(contains("0:42"), contains("no plan")),
        reason: "the step should be reported as one without a plan",
      );
      expect(
        err.join("\n"),
        allOf(contains("the deck"), contains("Launch/liftoff")),
        reason: "the presenter should know which planned times are left out",
      );
    });

    for (final (text, said) in [
      ("{", "is no JSON"),
      ("[]", "holds no runs"),
      ('{"runs": []}', "holds no plan"),
    ]) {
      test("is named when it holds $text", () {
        file.writeAsStringSync(text);
        expect(
          reported,
          throwsA(
            isA<CommandException>().having(
              (error) => error.message,
              "message",
              allOf(contains(file.path), contains(said)),
            ),
          ),
          reason: "the message should say which file to look at",
        );
      });
    }

    test("that is not there yet says how to record the first", () {
      expect(
        reported,
        throwsA(
          isA<CommandException>().having(
            (error) => error.message,
            "message",
            allOf(
              contains("presentor run launch"),
              contains("Start rehearsal"),
              contains("presentor rehearsals launch"),
            ),
          ),
        ),
        reason: "a file name alone helps nobody to a first rehearsal",
      );
    });
  });
}
