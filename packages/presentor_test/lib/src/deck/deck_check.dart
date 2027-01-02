import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:ui" as ui;

import "package:crypto/crypto.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/card_binding.dart";
import "package:presentor_test/src/deck/change_sheet.dart";
import "package:presentor_test/src/deck/deck_list.dart";
import "package:presentor_test/src/deck/deck_places.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/deck/stage_stamp.dart";
import "package:presentor_test/src/deck/stage_words.dart";
import "package:presentor_test/src/lint.dart";
import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/motion/light_grid.dart";
import "package:presentor_test/src/motion/motion_finding.dart";
import "package:presentor_test/src/take.dart";
import "package:presentor_test/src/take_motion.dart";
import "package:presentor_timing/host.dart";

/// How wide the pictures at rest are that a check keeps.
const _pictureWidth = 640;

/// How wide the pictures are that tell whether a slide looks as it did.
const _lookWidth = 320;

/// How long a stage is watched past its motion.
const _watched = Duration(seconds: 1);

/// The longest a check draws the motion of one stage with 3D without a graphics
/// card, unless it is asked for all.
const _patience = Duration(seconds: 30);

/// How many frames are about as much work as looking at the layout of a stage
/// in one theme.
const _layoutFrames = 40;

/// How often a worker says how far it is. Each time it waits for the disk, which
/// takes long when that is busy.
const _noteEvery = Duration(seconds: 2);

/// The fewest frames that are worth a worker of their own.
const _leastShare = 90;

/// Into how many parts the work is cut, so that no worker is long at the last
/// stage while the others have nothing left: twice as many as the most workers.
const _shares = 12;

/// `presentor check`.
extension DeckCheck on DeckSession {
  /// Looks at every stage that changed since the last time, or at all that were
  /// asked for, and reports what it saw for the command line to put beside the
  /// rest.
  Future<ToolReport?> check() async {
    final memory = request.before == null
        ? null
        : CheckMemory.read(Directory(request.before!));
    final inputs = File("${work.folder.path}/${TalkInputs.file}");
    final stamps = inputs.existsSync() ? StageStamps(this, inputs) : null;
    final pictures = memory?.pictures ?? Directory("${out.path}/seen")
      ..createSync(recursive: true);

    if (!work.leads) _gatherTimeline();

    final stages = _stages(memory);
    final reasons = await _reasons(stages, stamps, memory);
    final looked = [
      for (final stage in stages)
        if (reasons[stage.name] != null) stage,
    ];
    final seen = await _lookAt(looked, pictures);
    if (seen == null) return null;

    _gatherTimeline();
    final words = await stageWords();
    final different = [
      for (final stage in looked)
        if (_looksDifferent(stage.before, seen[stage.name]!)) stage,
    ];
    final sheets = await tester.changeSheets(
      [
        for (final stage in different)
          for (final theme in _shownThemes(stage.before, seen[stage.name]!))
            StageChange(
              "${stage.place}${theme == themes.first.name ? "" : "  $theme"}",
              before: _picture(pictures, stage.before?.pictures[theme]),
              after: _picture(pictures, seen[stage.name]!.pictures[theme])!,
            ),
      ],
      themes.first,
      out,
    );
    return ToolReport("${looked.length} stages looked at", {
      "stages": [
        for (final stage in stages)
          {
            "name": stage.name,
            "place": stage.place,
            "slide": stage.asked.slide + 1,
            "why": ?reasons[stage.name],
            "isDifferent": different.contains(stage),
            "isNew": stage.before == null,
            "seen": ?_stamped(seen[stage.name], stage, stamps)?.toJson(),
          },
      ],
      "names": [for (final stage in _all) stage.name],
      "places": {for (final stage in _all) stage.name: stage.place},
      "words": [
        for (final stage in stages)
          for (final finding in _timesOf(stage, words(stage.asked)))
            finding.toJson(),
      ],
      "sheets": sheets,
      "timeline": jsonDecode(await resultOf(_timeline)),
    });
  }

  static const _timeline = "timeline";

  /// Plays the whole talk for its sounds, which takes seconds, unless another
  /// worker does.
  void _gatherTimeline() {
    if (!work.claim(_timeline)) return;
    work.finish(_timeline, jsonEncode(timelineJson()));
  }

  /// [seen] with what stands for all that [stage] is made of.
  SeenStage? _stamped(
    SeenStage? seen,
    _CheckedStage stage,
    StageStamps? stamps,
  ) => seen?._stampedWith(
    stamps?.of(stage.asked.slide, stage.asked.stage, reads: seen.reads) ??
        const {},
  );

  static File? _picture(Directory pictures, String? name) {
    if (name == null) return null;
    final file = File("${pictures.path}/$name");
    return file.existsSync() ? file : null;
  }

  List<({String name, String place})> get _all => [
    for (final stage in _named(places.find(const []), null))
      (name: stage.name, place: stage.place),
  ];

  List<_CheckedStage> _stages(CheckMemory? memory) {
    final wanted = {for (final asked in this.asked) (asked.slide, asked.stage)};
    return [
      for (final stage in _named(places.find(const []), memory))
        if (wanted.contains((stage.asked.slide, stage.asked.stage))) stage,
    ];
  }

  /// [asked] with a name for each that no other has: its key, and which one it
  /// is where a key comes back.
  List<_CheckedStage> _named(List<AskedStage> asked, CheckMemory? memory) {
    final counts = <String, int>{};
    return [
      for (final stage in asked)
        if (play.stageKey(stage.slide, stage.stage) case final key)
          if (counts.update(key, (n) => n + 1, ifAbsent: () => 1) case final n)
            if (n == 1 ? key : "$key#$n" case final name)
              _CheckedStage(
                stage,
                key: key,
                name: name,
                place: places.placeOf(stage.slide, stage.stage),
                before: memory?.stages[name],
              ),
    ];
  }

  /// Why each of [stages] has to be looked at, by name, without those that did
  /// not change.
  Future<Map<String, String>> _reasons(
    List<_CheckedStage> stages,
    StageStamps? stamps,
    CheckMemory? memory,
  ) async {
    final isAsked = request.places.isNotEmpty || tries.isNotEmpty;
    final reasons = <String, String>{
      for (final stage in stages)
        if (isAsked)
          stage.name: "asked for"
        else if (request.all)
          stage.name: "all"
        else
          stage.name: ?_changeOf(stage, stamps, memory),
    };
    final bySlide = <int, List<_CheckedStage>>{};
    for (final stage in stages) {
      if (reasons.containsKey(stage.name) || stage.before!.isDeep) continue;
      (bySlide[stage.asked.slide] ??= []).add(stage);
    }
    final items = {for (final slide in bySlide.keys) slide: "look_$slide"};
    for (final MapEntry(key: slide, value: here) in bySlide.entries) {
      if (!work.claim(items[slide]!)) continue;
      final changed = <String>[];
      for (final stage in here) {
        final (look, _) = await _lookOf(stage, themes.first);
        if (look != stage.before!.looks[themes.first.name]) {
          changed.add(stage.name);
        }
      }
      work.finish(items[slide]!, jsonEncode(changed));
    }
    for (final item in items.values) {
      final changed = jsonDecode(await resultOf(item)) as List;
      for (final name in changed) {
        reasons["$name"] = "how it looks";
      }
    }
    return reasons;
  }

  String? _changeOf(
    _CheckedStage stage,
    StageStamps? stamps,
    CheckMemory? memory,
  ) {
    final before = stage.before;
    if (before == null) return "never looked at before";
    if (stamps == null) return "no list of what the talk is made of";
    if (themes.any((theme) => !before.looks.containsKey(theme.name))) {
      return "not looked at in this theme before";
    }
    if (before.undrawn != null && _onCard) {
      return "its motion was not looked at before";
    }
    final now = stamps.of(
      stage.asked.slide,
      stage.asked.stage,
      reads: before.reads,
    );
    for (final MapEntry(:key, value: words) in StageStamps.words.entries) {
      if (before.stamp[key] == now[key]) continue;
      if (key != "shared") return words;
      return _changedFiles(memory!.shared, stamps.shared) ?? words;
    }
    return null;
  }

  static String? _changedFiles(
    Map<String, String> before,
    Map<String, String> now,
  ) {
    final changed = {
      for (final file in {...before.keys, ...now.keys})
        if (before[file] != now[file]) file,
    }.toList();
    if (changed.isEmpty) return null;
    final more = changed.length - 1;
    return more == 0 ? changed.first : "${changed.first} and $more more";
  }

  bool get _onCard => TestWidgetsFlutterBinding.instance is CardBinding;

  /// A new take of [stage] in [theme] at [time], as the frames of a film. One
  /// that goes back in the same slide would keep what its widgets were doing by
  /// themselves.
  Future<Take> _filmTake(
    _CheckedStage stage,
    Brightness theme, [
    Duration time = Duration.zero,
  ]) async {
    await tester.pumpWidget(const SizedBox());
    return tester.take(
      deck,
      stage.asked.slide,
      brightness: theme,
      playthrough: play,
      use: DrawnFor.film,
      scale: _pictureWidth / deck.canvasSize.width,
      first: Moment(stage.asked.stage, time),
    );
  }

  /// What stands for how [stage] looks halfway through its motion and at rest,
  /// where this leaves the screen.
  Future<(String, Take)> _lookOf(_CheckedStage stage, Brightness theme) async {
    final end = scriptOf(stage.asked.slide, play)[stage.asked.stage].duration;
    final looks = <String>[];
    Take? take;
    for (final time in [end * 0.5, end]) {
      take = await _filmTake(stage, theme, time);
      final picture = await take.image(
        scale: _lookWidth / deck.canvasSize.width,
      );
      try {
        final data = await really(
          () => picture.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        looks.add("${md5.convert(data!.buffer.asUint8List())}");
      } finally {
        picture.dispose();
      }
    }
    return (looks.join(" "), take!);
  }

  /// Shares the look at [stages] with the other workers, and gives what was
  /// seen of each, or null when another worker leads.
  Future<Map<String, SeenStage>?> _lookAt(
    List<_CheckedStage> stages,
    Directory pictures,
  ) async {
    final total = stages.fold(
      0,
      (sum, stage) => sum + _framesOf(stage) + _layoutFrames * themes.length,
    );
    final share = request.hasDepth ? total : max(_leastShare, total ~/ _shares);
    final items = [
      for (final (index, stage) in stages.indexed) ...[
        for (final theme in themes)
          _Item(
            stage,
            theme,
            name: "stage_${index}_${theme.name}",
            until: theme == themes.first ? min(share, _framesOf(stage)) : 0,
          ),
        for (var from = share; from < _framesOf(stage); from += share)
          _Item(
            stage,
            themes.first,
            name: "stage_${index}_from_$from",
            from: from,
            until: min(from + share, _framesOf(stage)),
          ),
      ],
    ];
    var did = 0;
    final noted = Stopwatch()..start();
    for (final item in items) {
      if (!work.claim(item.name)) continue;
      final at = stages.indexOf(item.stage) + 1;
      work.tell(
        "drawing ${item.stage.place.split(" ").first}"
        "${stages.length == 1 ? "" : ", $at of ${stages.length}"}",
        total: total,
      );
      var ahead = 0;
      final result = await _see(
        item,
        pictures,
        onFrame: () {
          ahead++;
          if (noted.elapsed < _noteEvery) return;
          noted.reset();
          work.note(did + ahead);
        },
      );
      did += item.cost;
      work
        ..note(did)
        ..reach(FilmProgress.showed)
        ..finish(
          item.name,
          jsonEncode({
            "seen": result.toJson(),
            "knobsRead": knobsRead.toList(),
          }),
        );
    }
    if (!work.leads) return null;
    final results = <String, SeenStage>{};
    for (final item in items) {
      final result =
          jsonDecode(await resultOf(item.name)) as Map<String, Object?>;
      knobsRead.addAll((result["knobsRead"]! as List).cast<String>());
      final seen = SeenStage.fromJson(result["seen"]! as Map<String, Object?>);
      final other = results[item.stage.name];
      results[item.stage.name] = other == null ? seen : other._with(seen);
    }
    for (final stage in stages) {
      final parts = [
        for (final item in items)
          if (item.stage == stage && item.until > item.from) item,
      ];
      if (parts.length == 1) continue;
      final moved = await _motionOf(stage, [
        for (final part in parts) ..._lightIn(part),
      ]);
      results[stage.name] = moved._with(results[stage.name]!);
    }
    return results;
  }

  /// How many frames the motion of [stage] is judged by.
  int _framesOf(_CheckedStage stage) =>
      (play.steps(stage.asked.slide)[stage.asked.stage].duration + _watched)
          .inFrames +
      1;

  File _lightOf(_Item part) => File("${work.folder.path}/${part.name}.light");

  List<LightGrid> _lightIn(_Item part) {
    final bytes = _lightOf(part).readAsBytesSync();
    final cells = bytes.length ~/ 4 ~/ (part.until - part.from);
    return LightGrid.ofBytes(
      bytes,
      columns: LightGrid.standardColumns,
      rows: cells ~/ LightGrid.standardColumns,
    );
  }

  /// What [light], every frame of [stage], tells about its motion, with
  /// its jumps looked at again in [take] or a new one.
  Future<SeenStage> _motionOf(
    _CheckedStage stage,
    List<LightGrid> light, {
    Take? take,
  }) async {
    final seen = deck.judgeMotion(light, stage.asked.slide, stage.asked.stage);
    final found = seen.every((it) => it.finding.rule != MotionRule.jump)
        ? seen
        : await (take ?? await _filmTake(stage, themes.first)).confirmed(seen);
    return SeenStage(
      stamp: const {},
      at: DateTime.now(),
      looks: const {},
      pictures: const {},
      findings: [
        for (final SlideMotionFinding(:finding, :from, :to) in found)
          stage.finding(
            finding.level,
            message: "${finding.rule.name}: ${finding.message}",
            time: from == to
                ? from.seconds
                : "${from.seconds} to ${to.seconds}",
          ),
      ],
      motion: "${md5.convert(LightGrid.bytesOf(light))}",
      reads: const {},
    );
  }

  /// Looks at the part of a stage that [item] is, calling [onFrame] for every
  /// frame of its motion.
  Future<SeenStage> _see(
    _Item item,
    Directory pictures, {
    required void Function() onFrame,
  }) async {
    final reads = <String>{};
    startNotingReads(item.stage.asked.slide, into: reads);
    try {
      return await _seeReading(item, pictures, reads, onFrame: onFrame);
    } finally {
      stopNotingReads();
    }
  }

  Future<SeenStage> _seeReading(
    _Item item,
    Directory pictures,
    Set<String> reads, {
    required void Function() onFrame,
  }) async {
    final _Item(:stage, :theme, :from, :until) = item;
    final index = stage.asked.stage;
    final isFirst = from == 0;
    final take = await _filmTake(stage, theme);
    await tester.waitUntilReady(take.canvas);
    final isDeep = take.canvas.holdsWhatGetsReady;

    SeenStage? moved;
    Duration? undrawn;
    if (until > from) {
      final cost = isDeep && request.hasDepth && !_onCard
          ? await _costOf(take, index)
          : Duration.zero;
      final needed = cost * (until - from);
      if (needed > _patience && !request.all) {
        undrawn = needed;
      } else {
        final light = <LightGrid>[];
        for (var frame = 0; frame < from; frame++) {
          await take.seek(stage: index, time: frame.frames);
        }
        for (var frame = from; frame < until; frame++) {
          light.add(await take.lightAt(Moment(index, frame.frames)));
          onFrame();
        }
        if (isFirst && until == _framesOf(stage)) {
          moved = await _motionOf(stage, light, take: isDeep ? take : null);
        } else {
          _lightOf(item).writeAsBytesSync(LightGrid.bytesOf(light));
        }
      }
    }
    final seen = isFirst
        ? await _stillOf(
            stage,
            isDeep || until == 0 ? take : await _filmTake(stage, theme),
            pictures,
          )
        : SeenStage(
            stamp: const {},
            at: DateTime.now(),
            looks: const {},
            pictures: const {},
            findings: const [],
          );
    return SeenStage(
      stamp: const {},
      at: seen.at,
      looks: seen.looks,
      pictures: seen.pictures,
      findings: [...?moved?.findings, ...seen.findings],
      motion: moved?.motion,
      undrawn: undrawn,
      reads: isDeep ? null : reads,
      isDeep: isDeep,
    );
  }

  /// The layout of [stage] in [take], which starts at it, and how it looks.
  Future<SeenStage> _stillOf(
    _CheckedStage stage,
    Take take,
    Directory pictures,
  ) async {
    final index = stage.asked.stage;
    final theme = take.brightness.name;
    final isDeep = take.canvas.holdsWhatGetsReady;
    final layout = await take.lint(during: true, stages: [index]);
    noteKnobs(take);
    final (look, atRest) = isDeep
        ? ("", take)
        : await _lookOf(stage, take.brightness);
    await atRest.seek(stage: index, time: take.script[index].duration);
    final png = await atRest.png(scale: _pictureWidth / deck.canvasSize.width);
    final name = "${md5.convert(png)}.png";
    final file = File("${pictures.path}/$name");
    if (!file.existsSync()) file.replaceWithBytes(png);
    return SeenStage(
      stamp: const {},
      at: DateTime.now(),
      looks: {theme: look},
      pictures: {theme: name},
      findings: [
        for (final LintFinding(:level, :rule, :message, :moment) in layout)
          stage.finding(
            level,
            message: "$rule: $message",
            time: moment!.seconds,
            theme: theme,
          ),
      ],
    );
  }

  /// How long a next frame of [stage] takes to draw.
  Future<Duration> _costOf(Take take, int stage) async {
    final end = take.script[stage].duration;
    final since = Stopwatch()..start();
    await take.seek(stage: stage, time: end + 1.frames);
    await take
        .image(scale: _lookWidth / deck.canvasSize.width)
        .then((picture) => picture.dispose());
    return since.elapsed;
  }

  /// Whether a stage that is as [now] looks or moves in another way than
  /// [before], as far as can be told.
  static bool _looksDifferent(SeenStage? before, SeenStage now) =>
      before == null ||
      before.motion != now.motion ||
      _shownThemes(before, now).isNotEmpty;

  /// The themes whose picture differs, the first one for a new stage.
  static List<String> _shownThemes(SeenStage? before, SeenStage now) {
    if (before == null) return [now.pictures.keys.first];
    final changed = [
      for (final MapEntry(key: theme, value: name) in now.pictures.entries)
        if (before.pictures[theme] != name) theme,
    ];
    return changed.take(1).toList();
  }

  /// What does not fit in the times of [stage].
  Iterable<CheckFinding> _timesOf(_CheckedStage stage, StageWords words) sync* {
    CheckFinding look(String message) => CheckFinding(
      CheckLevel.look,
      place: stage.place,
      key: stage.name,
      message: message,
    );
    final StageWords(:planned, :aloud, :moves, :usually) = words;
    if (planned == null) return;
    if (aloud > planned * (1 + _shareOff)) {
      yield look(
        "words: the notes take ${aloud.clock} to read aloud and the plan is "
        "${planned.clock}",
      );
    }
    if (moves > planned) {
      yield look(
        "time: it moves for ${moves.clock} and the plan is ${planned.clock}",
      );
    }
    if (usually == null) return;
    final off = usually - planned;
    if (off.abs() < _leastOff || off.abs() < planned * _shareOff) return;
    yield look(
      "time: it usually takes ${usually.clock} in rehearsals, "
      "${off.abs().clock} ${off.isNegative ? "less" : "more"} than planned",
    );
  }

  /// A rehearsal is off its plan by at least this, and by this share of it, as
  /// is the guess of how long the notes take.
  static const _leastOff = Duration(seconds: 10);
  static const _shareOff = 0.2;
}

class _CheckedStage {
  const _CheckedStage(
    this.asked, {
    required this.key,
    required this.name,
    required this.place,
    required this.before,
  });

  final AskedStage asked;
  final String key;
  final String name;
  final String place;
  final SeenStage? before;

  CheckFinding finding(
    LintLevel level, {
    required String message,
    required String time,
    String? theme,
  }) => CheckFinding(
    switch (level) {
      LintLevel.problem => CheckLevel.problem,
      LintLevel.warning => CheckLevel.look,
    },
    place: place,
    key: name,
    message: message,
    time: time,
    theme: theme,
  );
}

/// The frames of the motion of [stage] in [theme] before [until], starting at
/// [from]. The one that starts at 0 is also about the layout.
class _Item {
  const _Item(
    this.stage,
    this.theme, {
    required this.name,
    required this.until,
    this.from = 0,
  });

  final _CheckedStage stage;
  final Brightness theme;
  final String name;
  final int from;
  final int until;

  int get cost => until - from + (from == 0 ? _layoutFrames : 0);
}

extension on SeenStage {
  SeenStage _stampedWith(Map<String, String> stamp) => SeenStage(
    stamp: stamp,
    at: at,
    looks: looks,
    pictures: pictures,
    findings: findings,
    motion: motion,
    undrawn: undrawn,
    reads: reads,
    isDeep: isDeep,
  );

  /// This with what [other] saw in another theme. What both found is told once.
  SeenStage _with(SeenStage other) {
    String textOf(CheckFinding finding) =>
        "${finding.level} ${finding.message} ${finding.time}";
    final mine = {for (final finding in findings) textOf(finding)};
    final theirs = {for (final finding in other.findings) textOf(finding)};
    return SeenStage(
      stamp: stamp,
      at: other.at,
      looks: {...looks, ...other.looks},
      pictures: {...pictures, ...other.pictures},
      findings: [
        for (final finding in findings)
          if (theirs.contains(textOf(finding))) finding._inBoth else finding,
        for (final finding in other.findings)
          if (!mine.contains(textOf(finding))) finding,
      ],
      motion: motion ?? other.motion,
      undrawn: undrawn ?? other.undrawn,
      reads: switch ((reads, other.reads)) {
        (final mine?, final theirs?) => {...mine, ...theirs},
        _ => null,
      },
      isDeep: isDeep || other.isDeep,
    );
  }
}

extension on CheckFinding {
  CheckFinding get _inBoth => CheckFinding(
    level,
    place: place,
    message: message,
    key: key,
    time: time,
    fix: fix,
  );
}

extension on RenderObject {
  /// Whether something in this gets ready by itself ([GettingReady]).
  bool get holdsWhatGetsReady {
    if (this is GettingReady) return true;
    var found = false;
    visitChildren((child) => found = found || child.holdsWhatGetsReady);
    return found;
  }
}
