import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/film_frames.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/picture_name.dart";
import "package:presentor_test/src/shared_work.dart";
import "package:presentor_test/src/take.dart";

/// One worker's part of a run of the deck tool: the deck it shows, what was
/// asked of it, and what every command shares, such as the slides it picks
/// and how the workers split them.
class DeckSession {
  /// The part of [request] that [work] leaves to this worker.
  DeckSession(this.tester, this.deck, this.request, this.out, this.work);

  /// Shows the slides.
  final WidgetTester tester;

  /// The deck, with what the talk's studio file plays as its studio layer
  /// ([Deck.withStudio]).
  final Deck deck;

  /// What the run was asked.
  final DeckRequest request;

  /// The folder the results go into.
  final Directory out;

  /// The run this tester shares with others.
  final SharedWork work;

  /// What the talk's studio file gives the deck: its settings and clips,
  /// and the holds its voices give.
  StudioLayer get studio => deck.studio ?? StudioLayer.none;

  /// The slides asked for, by index.
  late final List<int> slides = switch (request.slides) {
    null => List.generate(deck.slides.length, (index) => index),
    final slides => [for (final slide in slides) ..._find(slide)],
  };

  Iterable<int> _find(Object slide) {
    if (slide case final int index) {
      if (index < 0 || index >= deck.slides.length) {
        throw ArgumentError(
          "Slide ${index + 1} is not in ${deck.title}, "
          "which has ${deck.slides.length} slides",
        );
      }
      return [index];
    }
    final wanted = "$slide".toLowerCase();
    final found = [
      for (var index = 0; index < deck.slides.length; index++)
        if (slideName(index).toLowerCase().contains(wanted)) index,
    ];
    if (found.isEmpty) {
      throw ArgumentError(
        'No slide of ${deck.title} is called "$slide"; '
        "presentor deck list ${request.deck ?? "--sketch <file.dart>"} "
        "lists them",
      );
    }
    return found;
  }

  /// Shares the slides asked for among the workers: does [part] for each one
  /// this worker claims, and returns what it gave for every slide, in their
  /// order, or `null` when another worker leads.
  ///
  /// Each slide starts on an empty screen, so nothing of the slides this
  /// worker showed before it, such as their signals, is in what it reports.
  ///
  /// [andThen] is more to share, done once no slide is left to claim.
  Future<List<Map<String, Object?>>?> bySlide(
    Future<Map<String, Object?>> Function(int slide) part, {
    Future<void> Function()? andThen,
  }) async {
    final items = [
      for (final index in Iterable<int>.generate(slides.length)) "slide_$index",
    ];
    for (final (index, slide) in slides.indexed) {
      if (!work.claim(items[index])) continue;
      _knobsRead.clear();
      await tester.pumpWidget(const SizedBox());
      final result = await part(slide);
      work.finish(
        items[index],
        jsonEncode({...result, "knobsRead": _knobsRead.toList()}),
      );
    }
    await andThen?.call();
    if (!work.leads) return null;
    final results = [
      for (final item in items)
        jsonDecode(await resultOf(item)) as Map<String, Object?>,
    ];
    _knobsRead.addAll([
      for (final result in results)
        ...(result["knobsRead"]! as List).cast<String>(),
    ]);
    return results;
  }

  /// The result of [item], once its worker has it, calling [waiting] in the
  /// meantime.
  Future<String> resultOf(String item, {void Function()? waiting}) async {
    while (true) {
      if (work.result(item) case final result?) return result;
      waiting?.call();
      await really(() => Future<void>.delayed(10.ms));
    }
  }

  /// Runs [body] in real time and throws what it throws, which
  /// [WidgetTester.runAsync] only reports.
  Future<T> really<T>(Future<T> Function() body) async {
    late final T result;
    (Object, StackTrace)? failed;
    await tester.runAsync(() async {
      try {
        result = await body();
      } on Object catch (error, stack) {
        failed = (error, stack);
      }
    });
    if (failed case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
    return result;
  }

  /// The names of the knobs the slides read while they were shown, to tell
  /// a knob that was set but means nothing to these slides.
  final _knobsRead = <String>{};

  /// Whether this run can tell which knobs the slides read: commands that
  /// show slides can, the ones that only play their scripts cannot.
  bool get _knowsKnobs => switch (request.command) {
    DeckCommand.shoot ||
    DeckCommand.lint ||
    DeckCommand.check ||
    DeckCommand.probe => true,
    DeckCommand.list ||
    DeckCommand.script ||
    DeckCommand.handout ||
    DeckCommand.timeline ||
    DeckCommand.film => false,
  };

  /// Remembers which knobs [take] read, for [withUnreached].
  ///
  /// Throws an [ArgumentError] when one of them does not take the value the
  /// request gives it, since the picture would show its fallback.
  void noteKnobs(Take take) {
    _knobsRead.addAll(take.knobsRead);
    final asked = {...request.knobs.keys, ?request.vary?.knob};
    for (final setting in take.knobSettings) {
      if (setting.problem case final problem?
          when asked.contains(setting.name)) {
        throw ArgumentError('Invalid value for "${setting.name}". $problem');
      }
    }
  }

  String get _used => _knobsRead.isEmpty
      ? "These slides use no talk settings."
      : "These slides use ${_knobsRead.join(", ")}.";

  /// Adds a warning for every cell of the deck's own overrides (the
  /// studio's are the timeline's to report, once) that nothing reaches
  /// ([OverridesReach.unreachedIn]): a hold, beat or mark key no stage,
  /// beat or mark of the play has, such as a misspelled one, and a knob of
  /// the request that no slide shown read, where the
  /// command shows slides. A knob that no slide reads does not look like a
  /// knob that changes nothing; a shoot that compares the values of such a
  /// knob fails, since its columns would all be the same picture.
  ToolReport withUnreached(ToolReport report) {
    if (request.vary case (
      :final knob,
      values: _,
    ) when _knowsKnobs && !_knobsRead.contains(knob)) {
      throw ArgumentError(
        'These slides don\'t use "$knob". Changing it would give identical '
        "pictures. $_used",
      );
    }
    final found = Overrides({
      for (final MapEntry(key: cell, :value) in deck.overrides.cells.entries)
        if (cell.setting.kind.scripted) cell: value,
      ...knobsOf(request.knobs).cells,
    }).unreachedIn(play, knobsRead: _knowsKnobs ? _knobsRead : null);
    if (found.isEmpty) return report;
    final warnings = [
      for (final line in found.describe())
        if (line.startsWith("no slide shown reads"))
          "warning: $line. $_used"
        else
          "warning: $line",
    ];
    return ToolReport("${warnings.join("\n")}\n${report.text}", {
      ...report.json,
      "unreachedOverrides": found.toJson(),
    });
  }

  /// The deck played through with the knobs of the request, for every
  /// command and take that shows it with those knobs.
  late final Playthrough play = playWith(request.knobs);

  /// The deck played through with the deck's overrides and [knobs], with
  /// next pressed [DeckRequest.hold] after every stage came to rest, the time every
  /// command looks past it. So a stage starts from the last moment of the
  /// stage before that a film or a sheet shows, with every clock and loop
  /// where it was.
  Playthrough playWith(Map<String, Object?> knobs) => Playthrough(
    deck.slides,
    overrides: deck.playedOverrides.merge(knobsOf(knobs)),
    pacing: StagePacing.afterRest(request.hold),
  );

  /// [knobs], by name, as overrides; a knob without a value is left out.
  Overrides knobsOf(Map<String, Object?> knobs) => Overrides({
    for (final MapEntry(:key, :value) in knobs.entries)
      StudioSetting.knob.on(key): ?value,
  });

  /// How a report calls the slide at [index].
  String slideName(int index) {
    final slide = deck.slides[index];
    return switch (slide.label) {
      final label? => "$label [${slide.id}]",
      null => slide.id,
    };
  }

  /// The themes asked for.
  List<Brightness> get themes => [
    for (final theme in request.themes) Brightness.values.byName(theme),
  ];

  /// The stages of [slide] as [play] plays it ([Take.script]).
  List<ScriptStep> scriptOf(int slide, Playthrough play) =>
      deck.repeatable(slide, () => play.steps(slide));

  /// The selected stages that [script] has.
  List<int> stagesOf(List<ScriptStep> script) =>
      request.stages?.where((stage) => stage < script.length).toList() ??
      List.generate(script.length, (stage) => stage);

  /// The moments to show of each selected stage of [script].
  List<Moment> moments(List<ScriptStep> script, {bool film = false}) => [
    for (final stage in stagesOf(script))
      for (final time in _momentsOf(script[stage].duration, film: film))
        Moment(stage, time),
  ];

  List<Duration> _momentsOf(Duration end, {required bool film}) {
    final until = end + request.hold;
    if (film) return filmFramesUntil(until, request.fps);
    if (request.every case final every?) {
      final step = every < 1.frames ? 1.frames : every;
      return [
        for (var count = 0; step * count <= until; count++)
          (step * count).onFrame,
      ];
    }
    if (request.at.isNotEmpty) return request.at;
    return [end];
  }

  /// The line a slide gets when it has none of the selected stages.
  String noStages(int slide, List<ScriptStep> script) =>
      "${slideName(slide)}: none of the stages asked for; it has "
      "${script.length}";

  /// The name of the picture of [slide] in [theme], without its extension.
  String stillName(int slide, Brightness theme) =>
      "${deck.pictureName(slide)}_${theme.name}";
}

/// What a run found.
class ToolReport {
  /// A report that reads as [text] and holds [json].
  const ToolReport(this.text, this.json);

  /// The report for people and agents to read.
  final String text;

  /// The report as data.
  final Map<String, Object?> json;
}

/// What every slide of a run gave.
extension SlideResults on List<Map<String, Object?>> {
  /// The lists every slide holds under [key], in one.
  List<T> joined<T>(String key) => [
    for (final result in this) ...(result[key]! as List).cast<T>(),
  ];
}
