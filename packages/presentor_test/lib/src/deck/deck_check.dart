import "dart:convert";
import "dart:io";
import "dart:typed_data";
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

    final stages = _stages(memory);
    final reasons = await _reasons(stages, stamps, memory);
    final looked = [
      for (final stage in stages)
        if (reasons[stage.name] != null) stage,
    ];
    final seen = await _lookAt(looked, pictures);
    if (seen == null) return null;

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
      "timeline": timelineJson(),
    });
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
      final take = await _filmTake(
        slide,
        themes.first,
        first: Moment(here.first.asked.stage),
      );
      final changed = <String>[];
      for (final stage in here) {
        final look = await _lookOf(take, stage.asked.stage);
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

  Future<Take> _filmTake(
    int slide,
    Brightness theme, {
    required Moment first,
  }) async {
    await tester.pumpWidget(const SizedBox());
    return tester.take(
      deck,
      slide,
      brightness: theme,
      playthrough: play,
      use: DrawnFor.film,
      scale: _pictureWidth / deck.canvasSize.width,
      first: first,
    );
  }

  /// What stands for how [stage] looks halfway through its motion and at rest.
  Future<String> _lookOf(Take take, int stage) async {
    final end = take.script[stage].duration;
    final looks = <String>[];
    for (final time in [end * 0.5, end]) {
      await take.seek(stage: stage, time: time);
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
    return looks.join(" ");
  }

  /// Shares the look at [stages] with the other workers, and gives what was
  /// seen of each, or null when another worker leads.
  Future<Map<String, SeenStage>?> _lookAt(
    List<_CheckedStage> stages,
    Directory pictures,
  ) async {
    final items = [
      for (final (index, stage) in stages.indexed)
        for (final theme in themes)
          _Item(
            stage,
            theme,
            name: "stage_${index}_${theme.name}",
            frames:
                _layoutFrames +
                (theme == themes.first
                    ? (play
                                  .steps(stage.asked.slide)[stage.asked.stage]
                                  .duration +
                              _watched)
                          .inFrames
                    : 0),
          ),
    ];
    final total = items.fold(0, (sum, item) => sum + item.frames);
    var did = 0;
    for (final item in items) {
      if (!work.claim(item.name)) continue;
      final at = stages.indexOf(item.stage) + 1;
      work.tell(
        "drawing ${item.stage.place.split(" ").first}, $at of ${stages.length}",
        total: total,
      );
      var ahead = 0;
      final result = await _see(
        item,
        pictures,
        onFrame: () {
          ahead++;
          if (ahead % 30 == 0) work.note(did + ahead);
        },
      );
      did += item.frames;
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
    return results;
  }

  /// Looks at one stage in one theme: its layout at rest and in motion, and in
  /// the first theme every frame of its motion.
  Future<SeenStage> _see(
    _Item item,
    Directory pictures, {
    required void Function() onFrame,
  }) async {
    final reads = <String>{};
    Signals.debugOnRead = (signal) => reads.add(signal.nameInStamps);
    try {
      return await _seeReading(item, pictures, reads, onFrame: onFrame);
    } finally {
      Signals.debugOnRead = null;
    }
  }

  Future<SeenStage> _seeReading(
    _Item item,
    Directory pictures,
    Set<String> reads, {
    required void Function() onFrame,
  }) async {
    final _Item(:stage, :theme) = item;
    final (:slide, stage: index, from: _, until: _) = stage.asked;
    final step = scriptOf(slide, play)[index];
    final take = await _filmTake(
      slide,
      theme,
      first: Moment(index, step.duration),
    );
    final began = Stopwatch()..start();
    await tester.waitUntilReady(take.canvas);
    final isDeep = take.canvas.holdsWhatGetsReady;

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
      place: stage.place,
      key: stage.name,
      message: message,
      time: time,
      theme: theme,
    );

    final findings = <CheckFinding>[];
    String? motion;
    Duration? undrawn;
    if (theme == themes.first) {
      final frames = (step.duration + _watched).inFrames;
      final cost = isDeep && !_onCard ? await _costOf(take, index) : null;
      final needed = (cost ?? Duration.zero) * frames;
      if (needed > _patience && !request.all) {
        undrawn = needed;
      } else {
        final sink = _Digest();
        final found = await take.motion(
          stages: [index],
          after: _watched,
          onFrame: (light) {
            sink.add(light.light);
            onFrame();
          },
        );
        motion = sink.close();
        findings.addAll([
          for (final SlideMotionFinding(finding: seen, :from, :to) in found)
            finding(
              seen.level,
              message: "${seen.rule.name}: ${seen.message}",
              time: from == to
                  ? from.seconds
                  : "${from.seconds} to ${to.seconds}",
            ),
        ]);
      }
    }
    final layout = await take.lint(during: true, stages: [index]);
    findings.addAll([
      for (final LintFinding(:level, :rule, :message, :moment) in layout)
        finding(
          level,
          message: "$rule: $message",
          time: moment!.seconds,
          theme: theme.name,
        ),
    ]);
    noteKnobs(take);
    final look = isDeep ? "" : await _lookOf(take, index);
    await take.seek(stage: index, time: step.duration);
    final png = await take.png(scale: _pictureWidth / deck.canvasSize.width);
    final name = "${md5.convert(png)}.png";
    final file = File("${pictures.path}/$name");
    if (!file.existsSync()) file.replaceWithBytes(png);
    began.stop();
    return SeenStage(
      stamp: const {},
      at: DateTime.now(),
      looks: {theme.name: look},
      pictures: {theme.name: name},
      findings: findings,
      motion: motion,
      undrawn: undrawn,
      reads: isDeep ? null : reads,
      isDeep: isDeep,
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
}

class _Item {
  const _Item(
    this.stage,
    this.theme, {
    required this.name,
    required this.frames,
  });

  final _CheckedStage stage;
  final Brightness theme;
  final String name;
  final int frames;
}

/// What stands for everything added to it, in order.
class _Digest {
  _Digest() {
    _sink = md5.startChunkedConversion(
      ChunkedConversionSink.withCallback((digests) => _result = digests.single),
    );
  }

  late final ByteConversionSink _sink;
  late final Digest _result;

  void add(Float32List values) => _sink.add(
    values.buffer.asUint8List(values.offsetInBytes, values.lengthInBytes),
  );

  String close() {
    _sink.close();
    return "$_result";
  }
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
