import "dart:async";
import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/rehearsals_command.dart";
import "package:test/test.dart";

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
}
