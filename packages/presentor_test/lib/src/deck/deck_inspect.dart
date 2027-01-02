import "dart:convert";

import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/lint.dart";
import "package:presentor_test/src/probe.dart";
import "package:presentor_test/src/take.dart";

/// `presentor deck list`, `lint` and `probe`.
extension DeckInspect on DeckSession {
  /// The slides and how many stages each has.
  ToolReport list() {
    final lines = ["${deck.title}: ${deck.slides.length} slides"];
    final slides = <Map<String, Object?>>[];
    for (var index = 0; index < deck.slides.length; index++) {
      final steps = play.steps(index);
      final name = slideName(index);
      final stages = steps.length == 1 ? "1 stage" : "${steps.length} stages";
      lines.add("${"${index + 1}".padLeft(3)}  $name  ($stages)");
      slides.add({"slide": index + 1, "name": name, "stages": steps.length});
    }
    return ToolReport(lines.join("\n"), {"deck": deck.title, "slides": slides});
  }

  /// The layout problems of every slide.
  Future<ToolReport?> lint() async {
    final results = await bySlide(lintSlide);
    if (results == null) return null;
    final problems = results.fold(
      0,
      (sum, result) => sum + (result["problems"]! as int),
    );
    return ToolReport(
      [...results.joined<String>("lines"), "$problems problems"].join("\n"),
      {
        "slides": results.joined<Map<String, Object?>>("slides"),
        "problems": problems,
      },
    );
  }

  /// The findings of [slide], a line on each and how many are problems.
  Future<Map<String, Object?>> lintSlide(int slide) async {
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    var problems = 0;
    for (final theme in themes) {
      final take = await tester.take(
        deck,
        slide,
        brightness: theme,
        playthrough: play,
      );
      final themed = themes.length > 1 ? " ${theme.name}" : "";
      if (stagesOf(take.script).isEmpty) {
        lines.add(
          "${"${slide + 1}".padLeft(3)}  ${noStages(slide, take.script)}",
        );
        continue;
      }
      final findings = await take.lint(
        during: request.during,
        stages: request.stages,
      );
      noteKnobs(take);
      problems += findings
          .where((finding) => finding.level == LintLevel.problem)
          .length;
      lines.add(
        "${"${slide + 1}".padLeft(3)}  ${slideName(slide)}$themed: "
        "${findings.isEmpty ? "clean" : "${findings.length} findings"}",
      );
      for (final finding in findings) {
        lines.add("       $finding");
      }
      json.add({
        "slide": slide + 1,
        "theme": theme.name,
        "findings": [for (final finding in findings) finding.toJson()],
      });
    }
    return {"lines": lines, "slides": json, "problems": problems};
  }

  /// How every signal of every slide changes.
  Future<ToolReport?> probe() async {
    final results = await bySlide(_probeSlide);
    if (results == null) return null;
    return ToolReport(results.joined<String>("lines").join("\n"), {
      "slides": results.joined<Map<String, Object?>>("slides"),
    });
  }

  Future<Map<String, Object?>> _probeSlide(int slide) async {
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    final take = await tester.take(deck, slide, playthrough: play);
    lines.add("${slide + 1}  ${slideName(slide)}");
    if (stagesOf(take.script).isEmpty) {
      lines.add("  ${noStages(slide, take.script)}");
      return {"lines": lines, "slides": json};
    }
    if (request.at.isNotEmpty) {
      final looked = <Map<String, Object?>>[];
      for (final moment in moments(take.script)) {
        await take.seek(stage: moment.stage, time: moment.time);
        final values = {
          for (final MapEntry(:key, :value) in take.values.entries)
            key: jsonValueOf(deck.secrets ? coveredValueOf(value) : value),
        };
        lines.add("  $moment: ${jsonEncode(values)}");
        looked.add({...moment.toJson(), "values": values});
      }
      noteKnobs(take);
      json.add({"slide": slide + 1, "moments": looked});
      return {"lines": lines, "slides": json};
    }
    final traced = await take.timeline(
      hold: request.hold,
      stages: request.stages,
    );
    final timeline = deck.secrets ? traced.covered : traced;
    noteKnobs(take);
    final knobs = take.knobSettings;
    lines
      ..add(_indent(timeline.toText()))
      ..addAll([for (final knob in knobs) "  setting $knob"]);
    json.add({
      "slide": slide + 1,
      ...timeline.toJson(),
      "knobs": [for (final knob in knobs) knob.toJson()],
    });
    return {"lines": lines, "slides": json};
  }
}

String _indent(String text) =>
    text.split("\n").map((line) => "  $line").join("\n");
