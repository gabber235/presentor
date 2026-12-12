import "package:presentor_cli/src/setup/marker_block.dart";
import "package:test/test.dart";

void main() {
  group("upsertMarkedBlock", () {
    test("makes a file of only the block when there is none", () {
      expect(
        upsertMarkedBlock(null, "Hello"),
        "$blockBegin\nHello\n$blockEnd\n",
        reason: "a missing file becomes the block alone",
      );
    });

    test("adds the block after the person's text", () {
      const mine = "# My notes\n\nKeep the slides short.\n\n\n";
      final result = upsertMarkedBlock(mine, "Hello");
      expect(
        result,
        "# My notes\n\nKeep the slides short.\n\n$blockBegin\nHello\n$blockEnd\n",
        reason: "the block goes at the end, after one blank line",
      );
    });

    test("replaces only what is between the markers", () {
      const before =
          "Top\n$blockBegin\nOld words\n$blockEnd\nBottom, my own text\n";
      final result = upsertMarkedBlock(before, "New words");
      expect(
        result,
        "Top\n$blockBegin\nNew words\n$blockEnd\nBottom, my own text\n",
        reason: "text above and below the markers must stay as it was",
      );
      expect(
        upsertMarkedBlock(result, "New words"),
        result,
        reason: "writing the same block again changes nothing",
      );
    });

    for (final (text, why) in [
      ("A\n$blockBegin\nno end\n", "a begin without an end"),
      ("A\n$blockEnd\nno begin\n", "an end without a begin"),
      ("$blockEnd\n$blockBegin\n", "an end before the begin"),
      ("$blockBegin\na\n$blockEnd\n$blockBegin\nb\n$blockEnd\n", "two blocks"),
    ]) {
      test("refuses $why", () {
        expect(
          () => upsertMarkedBlock(text, "x"),
          throwsFormatException,
          reason: "with $why a write could eat the person's text",
        );
      });
    }
  });

  test("readMarkedBlock reads the body, or null without markers", () {
    expect(
      readMarkedBlock("a\n$blockBegin\n  body  \n$blockEnd\nb"),
      "body",
      reason: "the body comes back trimmed",
    );
    expect(
      readMarkedBlock("no block here"),
      isNull,
      reason: "a file without markers has no block",
    );
  });
}
