import "dart:io";

import "package:presentor/presentor.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/moment.dart";

/// `presentor deck timeline` and `script`.
extension DeckScript on DeckSession {
  /// Every stage, beat and mark with its times and where each value comes
  /// from, paced as the film and the launcher's studio pace it
  /// ([StudioTimeline.filmed]).
  ToolReport timeline() {
    final timeline = StudioTimeline.filmed(
      deck,
      knobs: knobsOf(request.knobs),
      slides: request.slides == null ? null : slides,
    );
    final sounds = LiveSounds.of(
      deck,
      timeline.play,
      overrides: deck.playedOverrides,
    );
    return ToolReport(timeline.text, {
      ...timeline.json,
      "repeatedEffects": sounds.repetitions(timeline.clips),
      "namedSounds": [
        ...{
          for (final track in {
            for (final bed in sounds.beds) ...bed.tracks,
            ...sounds.effects,
          }) ...[track.name, ...track.alternatives],
        },
      ],
    });
  }

  /// What every step says and does, next to its plan and its rehearsals.
  Future<ToolReport> script() async {
    final history = switch (request.rehearsals) {
      final path? when File(path).existsSync() => await tester.runAsync(
        () => RehearsalFile(path).load(),
      ),
      _ => null,
    };
    final lines = <String>[
      "| Step | Slide | Says | Read aloud | Moves | Animates | Plan | "
          "Rehearsed | Flags |",
      "|---|---|---|---|---|---|---|---|---|",
    ];
    final steps = <Map<String, Object?>>[];
    var planned = Duration.zero;
    var animates = Duration.zero;
    var reading = Duration.zero;
    for (var index = 0; index < deck.slides.length; index++) {
      if (!slides.contains(index)) continue;
      final script = play.steps(index);
      for (final (stage, step) in script.indexed) {
        final usually = history?.usually(play.stageKey(index, stage));
        final aloud = step.notes.readAloud;
        final flags = [
          if (step.planned == null) "no plan",
          if (step.planned case final plan? when step.duration > plan)
            "animates past plan",
          if (step.planned case final plan? when aloud > plan)
            "notes run past plan",
          if (step.notes.isEmpty) "says nothing",
          if (step.moves.isEmpty) "moves nothing",
        ];
        planned += step.planned ?? Duration.zero;
        reading += aloud;
        animates += step.duration;
        final says = [
          for (final note in step.notes)
            (request.reveal ? note : note.covered).text,
        ].join(" ");
        lines.add(
          "| ${index + 1}.${stage + 1} | ${deck.slides[index].label ?? deck.slides[index].id} "
          "| ${_short(says, 60)} | ${_clock(aloud)} "
          "| ${_short(step.moves.join(", "), 40)} "
          "| ${formatSeconds(step.duration)} "
          "| ${_clock(step.planned)} | ${_clock(usually)} | ${flags.join("; ")} |",
        );
        steps.add({
          "step": "${index + 1}.${stage + 1}",
          "says": says,
          "readAloudMs": aloud.inMilliseconds,
          "moves": step.moves,
          "animatesMs": step.duration.inMilliseconds,
          "plannedMs": ?step.planned?.inMilliseconds,
          "rehearsedMs": ?usually?.inMilliseconds,
          "flags": flags,
        });
      }
    }
    lines.add(
      "\nPlanned ${_clock(planned)} of ${_clock(deck.plannedDuration)}; "
      "animation alone ${_clock(animates)}; "
      "the notes read aloud ${_clock(reading)}",
    );
    return ToolReport(lines.join("\n"), {
      "steps": steps,
      "plannedMs": planned.inMilliseconds,
    });
  }
}

/// The words a minute a calm speaker says.
const _wordsAMinute = 150;

/// The notes of a step.
extension NotesAloud on List<ScriptNote> {
  /// About how long it takes to say them word for word, which tells notes
  /// that do not fit their plan before a rehearsal does.
  Duration get readAloud {
    final words = fold(0, (sum, note) => sum + note.text.words);
    return Duration(seconds: (words * 60 / _wordsAMinute).ceil());
  }
}

/// Text a person reads.
extension Words on String {
  /// How many words it has.
  int get words =>
      RegExp(r"\S*[\p{L}\p{N}]\S*", unicode: true).allMatches(this).length;
}

String _clock(Duration? time) {
  if (time == null) return "-";
  final seconds = time.inSeconds;
  return "${seconds ~/ 60}:${"${seconds % 60}".padLeft(2, "0")}";
}

String _short(String text, int length) {
  final line = text.replaceAll("\n", " ").replaceAll("|", "/");
  return line.length <= length ? line : "${line.substring(0, length - 3)}...";
}
