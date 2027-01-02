import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/deck/deck_places.dart";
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

  /// How far past its motion a stage is looked at when nobody says so.
  static const _usualAfter = Duration(seconds: 1);

  /// How far past its motion to look at a stage.
  Duration get after => request.after ?? _usualAfter;

  /// Finds places in the deck and names them.
  late final places = DeckPlaces(
    deck,
    talk: request.deck,
    play: _paced(StagePacing.afterRest(after)),
    timeline: () => filmed,
  );

  /// When everything comes as the talk plays by itself, in a film and in the
  /// launcher's studio.
  late final filmed = StudioTimeline.filmed(deck);

  /// The stages asked for.
  late final List<AskedStage> asked = places.find(request.places);

  /// The slides asked for, by index.
  late final List<int> slides = {
    for (final asked in this.asked) asked.slide,
  }.toList();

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
      knobsRead.clear();
      await tester.pumpWidget(const SizedBox());
      final result = await part(slide);
      work.finish(
        items[index],
        jsonEncode({...result, "knobsRead": knobsRead.toList()}),
      );
    }
    await andThen?.call();
    if (!work.leads) return null;
    final results = [
      for (final item in items)
        jsonDecode(await resultOf(item)) as Map<String, Object?>,
    ];
    knobsRead.addAll([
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
  final Set<String> knobsRead = {};

  /// Whether this run can tell which knobs the slides read: commands that
  /// show slides can, the ones that only play their scripts cannot.
  bool get _knowsKnobs => switch (request.command) {
    DeckCommand.shoot || DeckCommand.check => true,
    DeckCommand.list => request.places.isNotEmpty,
    DeckCommand.handout || DeckCommand.timeline || DeckCommand.film => false,
  };

  /// The settings to play with in place of the talk's.
  late final List<TriedSetting> tries = [
    for (final text in request.tries) TriedSetting.parse(text),
  ];

  /// The setting whose values stand side by side, if any.
  TriedSetting? get varied => tries.where((tried) => tried.varies).firstOrNull;

  /// Remembers which knobs [take] read, for [withUnreached].
  ///
  /// Throws an [ArgumentError] when one of them does not take the value the
  /// request gives it, since the picture would show its fallback.
  void noteKnobs(Take take) {
    knobsRead.addAll(take.knobsRead);
    final tried = {
      for (final tried in tries)
        if (tried.cell.setting == StudioSetting.knob) tried.cell.key,
    };
    for (final setting in take.knobSettings) {
      if (setting.problem case final problem?
          when tried.contains(setting.name)) {
        throw ArgumentError('Invalid value for "${setting.name}". $problem');
      }
    }
  }

  String get _used => knobsRead.isEmpty
      ? "These slides use no talk settings."
      : "These slides use ${knobsRead.join(", ")}.";

  /// Adds a warning for every cell of the deck's own overrides (the
  /// studio's are told once, by `presentor check`) and of the settings tried
  /// that nothing reaches ([OverridesReach.unreachedIn]): a hold, beat or mark
  /// key no stage, beat or mark of the play has, such as a misspelled one, and a
  /// tried knob that no slide shown read, where the command shows slides. A knob
  /// that no slide reads does not look like a knob that changes nothing; a shoot
  /// that compares the values of such a knob fails, since its columns would all
  /// be the same picture.
  ToolReport withUnreached(ToolReport report) {
    if (varied?.cell case (
      :final key,
      setting: StudioSetting.knob,
    ) when _knowsKnobs && !knobsRead.contains(key)) {
      throw ArgumentError(
        'These slides don\'t use "$key". Changing it would give identical '
        "pictures. $_used",
      );
    }
    final found = Overrides({
      for (final MapEntry(key: cell, :value) in deck.overrides.cells.entries)
        if (cell.setting.kind.scripted) cell: value,
      for (final tried in tries) tried.cell: tried.values.first,
    }).unreachedIn(play, knobsRead: _knowsKnobs ? knobsRead : null);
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

  /// The deck played through with the settings tried, for every command and
  /// take that shows it with those.
  ///
  /// Next is pressed [after] every stage came to rest, the time every command
  /// looks past it, so a stage starts from the last moment of the stage before
  /// that a sheet shows, with every clock and loop where it was. A time of the
  /// talk shows what the film shows then, so there it is pressed when the film
  /// does.
  late final Playthrough play = asked.any((asked) => asked.from != null)
      ? filmed.play
      : places.play;

  Playthrough _paced(StagePacing pacing, [Overrides? tried]) => Playthrough(
    deck.slides,
    overrides: deck.playedOverrides.merge(tried ?? Overrides.none),
    pacing: pacing,
  );

  /// The deck to be played through once more as [play] is.
  Playthrough playAgain() => _paced(play.pacing);

  /// The deck played through with the value of [varied] at [index].
  Playthrough playWith(TriedSetting varied, int index) =>
      _paced(play.pacing, Overrides({varied.cell: varied.values[index]}));

  /// The themes asked for.
  List<Brightness> get themes => [
    for (final theme in request.themes) Brightness.values.byName(theme),
  ];

  /// The stages of [slide] that were asked for.
  List<int> stagesOf(int slide) => {
    for (final asked in this.asked)
      if (asked.slide == slide) asked.stage,
  }.toList();

  /// The stages of [slide] as [play] plays it ([Take.script]).
  List<ScriptStep> scriptOf(int slide, Playthrough play) =>
      deck.repeatable(slide, () => play.steps(slide));

  /// The moments to show of [slide], whose stages are [script].
  List<Moment> moments(int slide, List<ScriptStep> script) => [
    for (final asked in this.asked)
      if (asked.slide == slide)
        for (final time in _momentsOf(asked, script[asked.stage].duration))
          Moment(asked.stage, time),
  ];

  List<Duration> _momentsOf(AskedStage asked, Duration end) {
    final (slide: _, stage: _, :from, :until) = asked;
    if (from != null && until == null) return [from];
    final first = from ?? Duration.zero;
    final last = until ?? end + after;
    if (request.every case final every?) {
      final step = every < 1.frames ? 1.frames : every;
      return [for (var time = first; time <= last; time += step) time.onFrame];
    }
    if (request.at.isNotEmpty) return request.at;
    if (until == null) return [end];
    return [if (end < first) first else if (end > last) last else end];
  }

  /// The scale that makes a picture of a slide [width] dots wide, or null
  /// without one.
  double? scaleOf(int? width) =>
      width == null ? null : width / deck.canvasSize.width;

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
