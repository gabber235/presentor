import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:test/test.dart";

void main() {
  test("an error every worker tells of is one error", () {
    const error =
        "lib/talk.dart:3:7: Error: Expected ';'.\n  final a = 1\n        ^";
    const other = "lib/talk.dart:9:1: Error: Undefined name 'b'.\n  b\n  ^";
    expect(
      DeckFailure.reasonIn(
        "  Compilation failed for testPath=/a b/x_test.dart: $error\n$error",
      ),
      error,
      reason: "Two workers compile the same code",
    );
    expect(
      DeckFailure.reasonIn("$error\n$other\n$error\n$other"),
      "$error\nand 1 more error",
      reason: "The other one is counted once",
    );
  });

  test("a slide that fails while it is loaded says why", () {
    expect(
      DeckFailure.reasonIn(
        "00:00 +0 -1: loading /a b/x_test.dart [E]\n"
        '  Failed to load "/a b/x_test.dart": Bad state: No slide today\n'
        "  ../../wrong.dart 48:17  sketch\n"
        "  \n"
        "unhandled error during finalization of test:\n"
        "#0      _Directory._deleteSync (dart:io/directory_impl.dart:216:7)",
      ),
      "Bad state: No slide today\n  ../../wrong.dart 48:17  sketch",
      reason: "What Flutter says after it is not about the slide",
    );
  });
}
