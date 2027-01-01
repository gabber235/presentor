import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  final talk = <CaptionedStretch>[
    (
      start: Duration.zero,
      end: 10.seconds,
      notes: const [
        ScriptNote("Hello there."),
        ScriptNote("This is a <b> & more.", at: Duration(seconds: 4)),
        ScriptNote("It is Paris.", at: Duration(seconds: 8), secret: true),
      ],
    ),
    (
      start: 10.seconds,
      end: 12.seconds,
      notes: const [ScriptNote("Bye. Now.")],
    ),
  ];

  test("a note shows from its moment for as long as it takes to read", () {
    final captions = talk.captions();
    expect(
      [for (final caption in captions) (caption.start, caption.text)],
      [
        (Duration.zero, "Hello there."),
        (4.seconds, "This is a <b> & more."),
        (10.seconds, "Bye."),
        (11.seconds, "Now."),
      ],
      reason: "every note but the secret one should be there, by sentence",
    );
    expect(captions.first.end, 1200.ms, reason: "a short note goes by itself");
    expect(
      captions.last.end,
      12.seconds,
      reason: "none should outlast its stage",
    );
    expect(
      talk.captions(includeSecrets: true).map((caption) => caption.text),
      contains("It is Paris."),
      reason: "a revealed film may say its answers",
    );
  });

  test("a long sentence is cut into even pieces that follow each other", () {
    final sentence = List.filled(40, "word").join(" ");
    final captions = [
      (start: 1.seconds, end: 60.seconds, notes: [ScriptNote(sentence)]),
    ].captions();
    expect(captions, hasLength(3), reason: "199 letters take three pieces");
    expect(
      captions.map((caption) => caption.text.length),
      everyElement(lessThanOrEqualTo(84)),
      reason: "each piece should fit on two lines",
    );
    for (var index = 1; index < captions.length; index++) {
      expect(
        captions[index].start,
        captions[index - 1].end,
        reason: "no gap should fall inside a sentence",
      );
    }
    expect(
      captions.map((caption) => caption.text).join(" "),
      sentence,
      reason: "no word should get lost",
    );
  });

  test("captions are written for players and for web pages", () {
    final captions = talk.captions().within(3.seconds, 11.seconds);
    expect(captions.toSrt(), """
1
00:00:01,000 --> 00:00:02,500
This is a <b> & more.

2
00:00:07,000 --> 00:00:08,000
Bye.
""", reason: "the clock should be that of the film from its start");
    expect(captions.toVtt(), """
WEBVTT

00:00:01.000 --> 00:00:02.500
This is a &lt;b&gt; &amp; more.

00:00:07.000 --> 00:00:08.000
Bye.
""", reason: "a web page should not read the words as markup");
  });
}
