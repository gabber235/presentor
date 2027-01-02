import "dart:convert";
import "dart:math";

import "package:presentor/presentor.dart";
import "package:presentor_test/src/deck/deck_places.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/deck/stage_words.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/probe.dart";
import "package:presentor_test/src/take.dart";

/// `presentor list`.
extension DeckList on DeckSession {
  /// What there is in the talk: a line per stage, or all about the places asked
  /// for.
  Future<ToolReport?> list() async {
    if (request.places.isNotEmpty) return _inFull();
    if (!work.leads) return null;
    final words = await stageWords();
    final rows = [
      for (final asked in this.asked)
        _Row(places.placeOf(asked.slide, asked.stage), asked, words(asked)),
    ];
    final width = rows.fold(5, (most, row) => max(most, row.place.length));
    final lines = [
      "${deck.title}: ${_count(deck.slides.length, "slide")}, "
          "${_count(rows.length, "stage")}, plays ${filmed.length.clock} by itself",
      "",
      "${"place".padRight(width)}   moves   plan  usually  says",
    ];
    int? slide;
    for (final row in rows) {
      final label = deck.slides[row.asked.slide].label;
      if (row.asked.slide != slide && label != null) lines.add(label);
      slide = row.asked.slide;
      final StageWords(:moves, :planned, :usually, :says) = row.words;
      lines.add(
        [
          row.place.padRight(width),
          formatSeconds(moves).padLeft(7),
          (planned?.clock ?? "").padLeft(5),
          (usually?.clock ?? "").padLeft(7),
          says.shortTo(60),
        ].join("  ").trimRight(),
      );
    }
    final planned = rows.sumOf((words) => words.planned);
    final usually = rows.sumOf((words) => words.usually);
    lines.addAll([
      "",
      [
        "Read aloud ${rows.sumOf((words) => words.aloud).clock}",
        "planned ${planned.clock}"
            "${deck.plannedDuration == null ? "" : " of ${deck.plannedDuration!.clock}"}",
        if (usually > Duration.zero) "usually ${usually.clock}",
      ].join(", "),
    ]);
    return ToolReport(lines.join("\n"), {
      "deck": deck.title,
      "slides": [
        for (final slide in slides)
          {
            "slide": slide + 1,
            "id": deck.slides[slide].id,
            "label": deck.slides[slide].label,
            "stages": [
              for (final row in rows)
                if (row.asked.slide == slide) row.toJson(),
            ],
          },
      ],
    });
  }

  Future<ToolReport?> _inFull() async {
    final words = await stageWords();
    final results = await bySlide((slide) => _slideInFull(slide, words));
    if (results == null) return null;
    return ToolReport(results.joined<String>("lines").join("\n"), {
      "deck": deck.title,
      "slides": [
        for (final result in results)
          {...result}
            ..remove("lines")
            ..remove("knobsRead"),
      ],
    });
  }

  Future<Map<String, Object?>> _slideInFull(
    int slide,
    StageWords Function(AskedStage) words,
  ) async {
    final take = await tester.take(deck, slide, playthrough: play);
    final asked = [
      for (final asked in this.asked)
        if (asked.slide == slide) asked,
    ];
    final traced = request.at.isNotEmpty || asked.first.from != null
        ? null
        : await take.timeline(hold: after, stages: stagesOf(slide));
    final traces = (deck.secrets ? traced?.covered : traced)?.stages;
    final lines = ["${slide + 1}  ${places.nameOf(slide)}"];
    final stages = <Map<String, Object?>>[];
    for (final stage in stagesOf(slide)) {
      final here = asked.firstWhere((asked) => asked.stage == stage);
      final said = words(here);
      final timed = filmed.stageOf(slide, stage)!;
      final trace = traces?.firstWhere((trace) => trace.stage == stage);
      final values = trace == null ? await _valuesIn(take, stage) : null;
      lines.addAll([
        "",
        "${places.placeOf(slide, stage)}  at ${formatSeconds(timed.start)} of the talk",
        "  ${said.times(up: timed.length, hold: timed.hold == null ? null : timed.holdFrom.name)}",
        if (said.says.isNotEmpty) "  says: ${said.says}",
        for (final line in timed.lines.skip(1)) "  ${line.trimLeft()}",
        ...?trace?.moving,
        for (final MapEntry(:key, :value) in (values ?? const {}).entries)
          "  +$key  ${jsonEncode(value)}",
      ]);
      stages.add({
        ...timed.json,
        "place": places.placeOf(slide, stage),
        ...said.toJson(),
        "signals": ?trace?.toJson()["signals"],
        "values": ?values,
      });
    }
    noteKnobs(take);
    final knobs = take.knobSettings;
    return {
      "lines": [
        ...lines,
        if (knobs.isNotEmpty) ...[
          "",
          for (final knob in knobs) "setting $knob",
        ],
        "",
      ],
      "slide": slide + 1,
      "id": deck.slides[slide].id,
      "label": deck.slides[slide].label,
      "stages": stages,
      "settings": [for (final knob in knobs) knob.toJson()],
    };
  }

  /// The value of every signal at the moments of [stage] asked for, by moment.
  Future<Map<String, Map<String, Object?>>> _valuesIn(
    Take take,
    int stage,
  ) async {
    final found = <String, Map<String, Object?>>{};
    for (final moment in moments(take.slide, take.script)) {
      if (moment.stage != stage) continue;
      await take.seek(stage: stage, time: moment.time);
      found[moment.seconds] = {
        for (final MapEntry(:key, :value) in take.values.entries)
          key: jsonValueOf(deck.secrets ? coveredValueOf(value) : value),
      };
    }
    return found;
  }

  /// Every stage, beat and mark with its times and where each value comes
  /// from, paced as the film and the launcher's studio pace it
  /// ([StudioTimeline.filmed]).
  ToolReport timeline() => ToolReport(filmed.text, timelineJson());

  /// [filmed] as JSON, with the sounds that repeat and those the talk names.
  Map<String, Object?> timelineJson() {
    final sounds = LiveSounds.of(
      deck,
      filmed.play,
      overrides: deck.playedOverrides,
    );
    return {
      ...filmed.json,
      "repeatedEffects": sounds.repetitions(filmed.clips),
      "namedSounds": [
        ...{
          for (final track in {
            for (final bed in sounds.beds) ...bed.tracks,
            ...sounds.effects,
          }) ...[track.name, ...track.alternatives],
        },
      ],
    };
  }
}

class _Row {
  const _Row(this.place, this.asked, this.words);

  final String place;
  final AskedStage asked;
  final StageWords words;

  Map<String, Object?> toJson() => {
    "place": place,
    "stage": asked.stage + 1,
    ...words.toJson(),
  };
}

extension on List<_Row> {
  Duration sumOf(Duration? Function(StageWords words) time) => fold(
    Duration.zero,
    (sum, row) => sum + (time(row.words) ?? Duration.zero),
  );
}

String _count(int count, String thing) =>
    "$count $thing${count == 1 ? "" : "s"}";
