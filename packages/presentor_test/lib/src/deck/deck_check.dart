import "package:presentor_test/src/deck/deck_inspect.dart";
import "package:presentor_test/src/deck/deck_script.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/deck/deck_shoot.dart";
import "package:presentor_test/src/frame/frame.dart";
import "package:presentor_test/src/take.dart";

/// `presentor deck check`.
extension DeckCheck on DeckSession {
  /// What an agent looks at after a change, in one run: the layout problems
  /// of every slide, how full it is, how its notes fit its plan, and a
  /// picture of every stage at rest.
  Future<ToolReport?> check() async {
    final results = await bySlide((slide) async {
      final lint = await lintSlide(slide);
      final shot = await shootSlide(slide);
      return {
        ...lint,
        "findings": lint["lines"],
        "files": shot["files"],
        "words": await _wordsOn(slide),
      };
    });
    if (results == null) return null;
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    var problems = 0;
    for (final (index, result) in results.indexed) {
      final slide = slides[index];
      final steps = play.steps(slide);
      final planned = steps.fold(
        Duration.zero,
        (sum, step) => sum + (step.planned ?? Duration.zero),
      );
      final aloud = steps.fold(
        Duration.zero,
        (sum, step) => sum + step.notes.readAloud,
      );
      final files = (result["files"]! as List).cast<Map<String, Object?>>();
      problems += result["problems"]! as int;
      lines
        ..addAll((result["findings"]! as List).cast<String>())
        ..add(
          "       ${result["words"]} words on it; notes "
          "${aloud.inSeconds}s read aloud, "
          "${planned == Duration.zero ? "no plan" : "plan ${planned.inSeconds}s"}",
        )
        ..addAll([for (final file in files) "       ${file["path"]}"]);
      json.add({
        "slide": slide + 1,
        "name": slideName(slide),
        "problems": result["problems"],
        "themes": result["slides"],
        "words": result["words"],
        "readAloudMs": aloud.inMilliseconds,
        "plannedMs": planned.inMilliseconds,
        "files": files,
      });
    }
    lines.add(
      "$problems problems. Look at every picture before you say it is done.",
    );
    return ToolReport(lines.join("\n"), {"slides": json, "problems": problems});
  }

  /// The most words [slide] shows at once when a stage is at rest.
  Future<int> _wordsOn(int slide) async {
    final take = await tester.take(
      deck,
      slide,
      brightness: themes.first,
      playthrough: play,
    );
    var most = 0;
    for (final stage in stagesOf(take.script)) {
      await take.seek(stage: stage, time: take.script[stage].duration);
      final words = take
          .frame()
          .shapes
          .where((shape) => shape.kind == ShapeKind.text)
          .fold(0, (sum, shape) => sum + (shape.label ?? "").words);
      if (words > most) most = words;
    }
    return most;
  }
}
