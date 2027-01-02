import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/check/check_finding.dart";
import "package:presentor_cli/src/check/check_memory.dart";
import "package:presentor_cli/src/check/studio_findings.dart";
import "package:presentor_cli/src/check/talk_inputs.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// What `presentor check` found on one talk, or on a draft in a file of its
/// own.
class TalkCheck {
  const TalkCheck._(
    this.name, {
    required this.findings,
    required this.earlier,
    required this.looked,
    required this.total,
    required this.lines,
    required this.pictures,
    required this.timeline,
  });

  /// A talk that could not be looked at for [reason].
  TalkCheck.failed(this.name, String reason)
    : findings = [
        CheckFinding(CheckLevel.problem, place: name, message: reason),
      ],
      earlier = const [],
      looked = 0,
      total = 0,
      lines = const ["Nothing of it was looked at."],
      pictures = const [],
      timeline = const {};

  /// Looks at what [asked] asks of [talk] in [folder], and remembers it for the
  /// next time.
  static Future<TalkCheck> of(
    TalksFolder folder,
    Talk talk,
    DeckRequest asked,
  ) async {
    final since = Stopwatch()..start();
    final memory = CheckMemory.read(
      Directory(p.join(folder.root, "build", DeckCommand.check.name, talk.id)),
    );
    final inputs = TalkInputs.of(folder, talk);
    final digest = inputs == null ? null : _digestOf(inputs, talk, asked);
    final isWhole = asked.places.isEmpty && asked.tries.isEmpty;
    final isSame = digest != null && memory.digest == digest;
    if (memory.report case final report?
        when isWhole &&
            !asked.all &&
            isSame &&
            memory.stages.values.every((stage) => stage.undrawn == null)) {
      return _Look(
        name: talk.id,
        asked: asked,
        memory: memory,
        isSame: isSame,
        json: report,
        settled: [
          for (final finding in report["settled"]! as List)
            CheckFinding.fromJson((finding as Map).cast<String, Object?>()),
        ],
      ).told(since.elapsed);
    }

    final json = (await deckRun(asked.about(talk.id), inputs: inputs)).json;
    final timeline = (json["timeline"]! as Map).cast<String, Object?>();
    final settled = [
      ...StudioFolder(folder, deckTimeline).findingsIn(talk, timeline),
      ?_unreachedIn(json["unreachedOverrides"], talk.id),
      for (final finding in json["words"]! as List)
        CheckFinding.fromJson((finding as Map).cast<String, Object?>()),
    ];
    final after = inputs == null
        ? null
        : TalkInputs.of(folder, talk, before: inputs);
    final isStill =
        after != null &&
        inputs != null &&
        _digestOf(after, talk, asked) == digest;
    final look = _Look(
      name: talk.id,
      asked: asked,
      memory: memory,
      isSame: isSame,
      json: json,
      settled: settled,
      unkept: inputs == null
          ? "What changed cannot be told before dart pub get ran here, so "
                "everything counts as changed."
          : isStill
          ? null
          : "The talk changed while it was looked at, so nothing of this is "
                "remembered. Run it again.",
    );
    if (isStill && asked.tries.isEmpty) {
      memory.write(
        look.seen,
        names: look.names.toSet(),
        shared: inputs.shared,
        at: isWhole ? DateTime.now() : memory.at ?? DateTime.now(),
        digest: isWhole ? digest : memory.digest,
        report: isWhole
            ? {
                "names": look.names,
                "places": look.places,
                "settled": [for (final finding in settled) finding.toJson()],
                "timeline": {"kinds": timeline["kinds"]},
              }
            : memory.report,
      );
    }
    return look.told(since.elapsed);
  }

  /// Looks at the draft [asked] names.
  static Future<TalkCheck> ofDraft(DeckRequest asked) async {
    final since = Stopwatch()..start();
    final json = (await deckRun(asked)).json;
    return _Look(
      name: p.basename(asked.sketch!),
      asked: asked,
      memory: null,
      json: json,
      settled: const [],
    ).told(since.elapsed);
  }

  /// The id of the talk, or the name of the draft.
  final String name;

  /// What was found now, and what was found before in the whole talk and still
  /// holds.
  final List<CheckFinding> findings;

  /// What was found before on a stage that did not change or was not asked for,
  /// with when.
  final List<(CheckFinding, DateTime)> earlier;

  /// How many stages were looked at.
  final int looked;

  /// How many stages there are.
  final int total;

  /// What was looked at and what was not, in words.
  final List<String> lines;

  /// The sheets with what changed, before beside now.
  final List<String> pictures;

  /// What a play of the talk reaches.
  final Map<String, Object?> timeline;

  /// What the code of the talk sets that no play of it reaches.
  static CheckFinding? _unreachedIn(Object? unreached, String talk) {
    if (unreached is! Map || unreached.isEmpty) return null;
    return CheckFinding(
      CheckLevel.look,
      place: talk,
      message: [
        "settings: no play reaches these, which the code or --try sets:",
        for (final MapEntry(key: setting, value: keys) in unreached.entries)
          for (final key in keys as List) "  $key:$setting",
      ].join("\n"),
      fix: "presentor list $talk <where> shows every key",
    );
  }

  /// What stands for everything that decides what a check of the whole talk
  /// finds.
  static String _digestOf(TalkInputs inputs, Talk talk, DeckRequest asked) {
    final rehearsals = File(talk.rehearsals);
    return [
      inputs.digest,
      ...asked.themes,
      if (asked.reveal) DeckOption.reveal.name,
      if (rehearsals.existsSync()) md5.convert(rehearsals.readAsBytesSync()),
    ].join(" ");
  }
}

/// What one look at a talk gave, in [json], beside what was known in [memory].
class _Look {
  _Look({
    required this.name,
    required this.asked,
    required this.memory,
    required this.json,
    required this.settled,
    this.isSame = false,
    this.unkept,
  });

  final String name;
  final DeckRequest asked;
  final CheckMemory? memory;
  final Map<String, Object?> json;

  /// What was found on the talk as a whole.
  final List<CheckFinding> settled;

  /// Whether all that the talk is made of is as it was in [memory].
  final bool isSame;

  /// Why nothing of this look is remembered, or null when it is.
  final String? unkept;

  late final List<String> names = (json["names"]! as List).cast<String>();
  late final Map<String, String> places = (json["places"]! as Map)
      .cast<String, String>();
  late final List<Map<String, Object?>> _stages = [
    for (final stage in json["stages"] as List? ?? const [])
      if ((stage as Map)["seen"] != null) stage.cast<String, Object?>(),
  ];
  late final Map<String, SeenStage> seen = {
    for (final stage in _stages)
      stage["name"]! as String: SeenStage.fromJson(
        (stage["seen"]! as Map).cast<String, Object?>(),
      ),
  };

  /// The stages that were not looked at now and still are in the talk.
  late final Map<String, SeenStage> _unseen = {
    for (final name in names)
      if (!seen.containsKey(name)) name: ?memory?.stages[name],
  };

  TalkCheck told(Duration took) {
    final findings = [
      ...settled,
      for (final stage in seen.values) ...stage.findings,
    ];
    final earlier = [
      for (final MapEntry(key: name, value: stage) in _unseen.entries)
        for (final finding in stage.findings)
          (finding.movedTo(places[name]!), stage.at),
    ];
    final pictures = [...?(json["sheets"] as List?)?.cast<String>()];
    final hasProblems = [
      ...findings,
      for (final (finding, _) in earlier) finding,
    ].any((finding) => finding.level == CheckLevel.problem);
    return TalkCheck._(
      name,
      findings: findings,
      earlier: earlier,
      looked: seen.length,
      total: names.length,
      pictures: pictures,
      timeline: (json["timeline"]! as Map).cast<String, Object?>(),
      lines: [
        [_checked(took, hasProblems: hasProblems), ?_skipped].join(" "),
        ?_why,
        ?_undrawn,
        ?_open(earlier),
        ?unkept,
        ?_changed,
        for (final picture in pictures)
          "${_hasBefore ? "Before and after" : "Pictures"}: "
              "${p.relative(picture)}",
      ],
    );
  }

  /// Whether there is nothing to compare with.
  bool get _isFirst => memory?.stages.isEmpty ?? true;

  bool get _isPicked => asked.places.isNotEmpty || asked.tries.isNotEmpty;

  String _checked(Duration took, {required bool hasProblems}) {
    final seconds = (took.inMilliseconds / 1000).ceil();
    final end = hasProblems ? "." : ": no problems in the talk.";
    if (names.isEmpty) return "It has no slides to look at$end";
    if (seen.isEmpty) {
      final why = isSame
          ? "Nothing changed since ${memory!.at!.short}"
          : "No stage shows what changed since ${memory!.at!.short}";
      return "$why, so none of ${names.length.stages} was looked at, "
          "in $seconds s$end";
    }
    final what = seen.length == names.length
        ? names.length == 1
              ? "the only stage"
              : "all ${names.length.stages}"
        : "${seen.length} of ${names.length.stages}";
    return "Checked $what, in $seconds s$end";
  }

  String? get _skipped {
    final skipped = names.length - seen.length;
    if (seen.isEmpty || skipped == 0) return null;
    return _isPicked
        ? "The other $skipped were not asked for."
        : "$skipped did not change since ${memory!.at!.short} and were "
              "skipped.";
  }

  /// What made the stages count as changed.
  String? get _why {
    if (_isPicked || asked.all || _isFirst) return null;
    final by = <String, List<String>>{};
    for (final stage in _stages) {
      (by[stage["why"]! as String] ??= []).add(
        (stage["place"]! as String).split(" ").first,
      );
    }
    if (by.isEmpty) return null;
    return "Changed: ${[for (final MapEntry(key: why, value: places) in by.entries) "$why (${places.length > 6 ? places.length.stages : places.join(", ")})"].join("; ")}.";
  }

  String? get _undrawn {
    final left = [
      for (final stage in [...seen.values, ..._unseen.values]) ?stage.undrawn,
    ];
    if (left.isEmpty) return null;
    final time = left.fold(Duration.zero, (sum, one) => sum + one);
    return "not checked: motion of ${left.length.stages} with 3D, no graphics "
        "card (about ${(time.inSeconds / 60).ceil()} min without; --all does "
        "it)";
  }

  static String? _open(List<(CheckFinding, DateTime)> earlier) {
    List<String> at(CheckLevel level) => [
      for (final (finding, _) in earlier)
        if (finding.level == level) finding.place.split(" ").first,
    ];
    final problems = at(CheckLevel.problem);
    final looks = at(CheckLevel.look);
    if (earlier.isEmpty) return null;
    return [
      if (problems.isNotEmpty)
        "Still open from before: ${problems.length.problems} in "
            "${problems.toSet().join(", ")}, listed above with its date.",
      if (looks.isNotEmpty)
        "${looks.length} to look at from before "
            "${looks.length == 1 ? "is" : "are"} in the report.",
    ].join(" ");
  }

  bool get _hasBefore => _stages.any((stage) => stage["isNew"] != true);

  String? get _changed {
    if (_stages.isEmpty || _isFirst) return null;
    final known = _stages.where((stage) => stage["isNew"] != true).toList();
    final added = _stages.length - known.length;
    final different = [
      for (final stage in known)
        if (stage["isDifferent"] == true) stage,
    ].length;
    return [
      if (added > 0)
        "${added.stages} ${added == 1 ? "was" : "were"} never looked at before.",
      if (known.isNotEmpty && different == 0)
        "None ${added > 0 ? "of the others" : "of them"} looks or moves in "
            "another way than before.",
      if (different > 0)
        "${different.stages} ${different == 1 ? "looks or moves" : "look or move"} "
            "in another way than before.",
    ].join(" ");
  }
}

/// How a report counts.
extension CheckCounts on int {
  /// Such as `1 stage`.
  String get stages => "$this ${this == 1 ? "stage" : "stages"}";

  /// Such as `2 problems`.
  String get problems => "$this ${this == 1 ? "problem" : "problems"}";
}

/// How a report says when.
extension CheckTime on DateTime {
  /// The time of a moment of today, with its day for another.
  String get short {
    final now = DateTime.now();
    final text = toIso8601String();
    final time = text.substring(11, 16);
    return now.year == year && now.month == month && now.day == day
        ? time
        : "${text.substring(0, 10)} $time";
  }
}
