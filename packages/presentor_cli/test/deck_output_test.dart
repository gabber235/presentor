import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_output.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("deck_output"));
  tearDown(() => folder.deleteSync(recursive: true));

  final film = DeckRequest.parse(const ["film", "starlink"]);

  String questionOf(DeckRequest asked, DeckWork work) => jsonEncode(
    asked
        .forRun(deck: "starlink", out: work.folder.path)
        .questionIn(work.folder.path),
  );

  /// Leaves a film of [code] behind that was stopped in its third stretch, as
  /// a run of another process, and gives what it was asked.
  String stopped({required String code}) {
    final work = DeckOutput(folder, "starlink").start()..note(madeOf: code);
    final question = questionOf(film, work);
    work.request.writeAsStringSync(
      jsonEncode(film.forRun(deck: "starlink", out: work.folder.path).toJson()),
    );
    final shared = Directory(p.join(work.folder.path, FilmProgress.shared))
      ..createSync();
    for (final name in [
      for (final stretch in ["stretch_0", "stretch_1"]) ...[
        "$stretch.mp4",
        "$stretch.done",
      ],
      "stretch_2.mp4",
      "stretch_2.claim",
    ]) {
      File(p.join(shared.path, name)).writeAsStringSync(name);
    }
    work.abandon();
    final stamp = p.basename(work.folder.path).split("-").last;
    work.folder.renameSync(p.join(folder.path, ".starlink-1-$stamp"));
    return question;
  }

  List<String> leftIn(DeckWork work) {
    final shared = Directory(p.join(work.folder.path, FilmProgress.shared));
    if (!shared.existsSync()) return const [];
    return [for (final file in shared.listSync()) p.basename(file.path)]
      ..sort();
  }

  test("a film that was stopped goes on with the stretches it has", () {
    final question = stopped(code: "1");
    final next = DeckOutput(
      folder,
      "starlink",
    ).start(question: question, madeOf: "1");
    addTearDown(next.remove);

    expect(next.stretches, 2, reason: "Two stretches were done");
    expect(leftIn(next), [
      for (final stretch in ["stretch_0", "stretch_1"]) ...[
        "$stretch.done",
        "$stretch.mp4",
      ],
    ], reason: "The one that was not done is made again");
  });

  test("a film of other code or another question starts over", () {
    for (final (code, width) in [("2", null), ("1", "640")]) {
      final question = stopped(code: "1");
      final work = DeckOutput(folder, "starlink").start(
        question: width == null
            ? question
            : questionOf(
                DeckRequest.parse(["film", "starlink", "--width", width]),
                DeckWork.kept(Directory(p.join(folder.path, "asks"))),
              ),
        madeOf: code,
      );

      expect(
        work.stretches,
        0,
        reason: "Made of $code and $width pixels wide is another film",
      );
      expect(
        folder.listSync().map((it) => p.basename(it.path)),
        isNot(contains(startsWith(".starlink-1-"))),
        reason: "What the stopped film left is of no use",
      );
      work.remove();
    }
  });
}
