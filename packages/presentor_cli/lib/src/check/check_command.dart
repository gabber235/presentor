import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/check/check_finding.dart";
import "package:presentor_cli/src/check/kind_importance.dart";
import "package:presentor_cli/src/check/talk_check.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/doctor/folder_checks.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";

/// `presentor check [talk] [where]`: everything that can be wrong with the
/// folder and its talks, in one run. Ends with exit code 1 when something is.
Future<void> runCheck(List<String> arguments) async {
  final asked = DeckCommand.check.read(arguments);
  if (asked == null) return;
  if (asked.sketch != null) {
    return _Report(
      asked,
      folder: null,
      talks: [await _try(asked.sketch!, () => TalkCheck.ofDraft(asked))],
    ).tell();
  }

  final root = TalksFolder.rootOf();
  final version = flutterVersionOnPath();
  final folder = await _ready(root);
  final talks = folder == null
      ? const <Talk>[]
      : asked.deck == null
      ? folder.talks
      : [folder.known(asked.deck!)];
  final ofFolder = version.then(
    (version) => doctorFolder(root, flutterVersion: version),
  );
  final checks = <TalkCheck>[];
  for (final (index, talk) in talks.indexed) {
    if (talks.length > 1) {
      stderr.writeln("${talk.id}, ${index + 1} of ${talks.length}");
    }
    final check = await _try(talk.id, () => TalkCheck.of(folder!, talk, asked));
    checks.add(check);
    if (!check.findings.any((it) => DeckFailure.isInCode(it.message))) continue;
    final rest = talks.length - index - 1;
    if (rest > 0) {
      stderr.writeln(
        "Stopped here: the other $rest are built together with this one.",
      );
    }
    break;
  }
  _Report(
    asked,
    folder: (root: root, findings: await ofFolder),
    talks: checks,
    left: talks.length - checks.length,
  ).tell();
}

/// The talks folder at [root] with its generated files written and its packages
/// fetched, or null when it cannot be read, which the findings on the folder
/// tell about.
Future<TalksFolder?> _ready(String root) async {
  final TalksFolder folder;
  try {
    folder = TalksFolder.read(root);
  } on Object {
    return null;
  }
  try {
    await generate(folder);
    if (!folder.isUpToDate) {
      stderr.writeln("getting the packages");
      await HostProgram.flutter().output(["pub", "get"], root);
    }
  } on CommandException {
    return folder;
  }
  return folder;
}

Future<TalkCheck> _try(String name, Future<TalkCheck> Function() check) async {
  try {
    return await check();
  } on DeckFailure catch (error) {
    return TalkCheck.failed(name, "it does not build or play: $error");
  } on StudioFileException catch (error) {
    return TalkCheck.failed(name, "settings: ${error.message}");
  } on CommandException catch (error) {
    return TalkCheck.failed(name, error.message);
  }
}

/// The version of the Flutter on the path, or `null` without one.
Future<String?> flutterVersionOnPath() async {
  try {
    final result = await HostProgram.flutter().run(["--version", "--machine"]);
    if (result.exitCode != 0) return null;
    final out = result.stdout as String;
    final json = jsonDecode(out.substring(out.indexOf("{")));
    return json is Map ? json["frameworkVersion"] as String? : null;
  } on Object {
    return null;
  }
}

/// Everything a check found, as it is told.
class _Report {
  _Report(
    this.asked, {
    required this.folder,
    required this.talks,
    this.left = 0,
  });

  final DeckRequest asked;
  final ({String root, List<DoctorFinding> findings})? folder;
  final List<TalkCheck> talks;

  /// How many talks were not looked at.
  final int left;

  /// The most findings of a talk on the screen.
  static const _most = 20;

  late final List<CheckFinding> _ofFolder = [
    for (final finding in folder?.findings ?? const <DoctorFinding>[])
      if (finding.level == DoctorLevel.problem ||
          finding.level == DoctorLevel.warning)
        CheckFinding(
          finding.level == DoctorLevel.problem
              ? CheckLevel.problem
              : CheckLevel.look,
          place: "folder",
          message: "${finding.check}: ${finding.message}",
          fix: finding.fix,
        ),
    if (talks.length > 1)
      ?kindImportance({for (final talk in talks) talk.name: talk.timeline}),
  ];

  late final List<String> _unchecked = [
    for (final finding in folder?.findings ?? const <DoctorFinding>[])
      if (finding.level == DoctorLevel.unchecked)
        "not checked: ${finding.check}. ${finding.message}",
    if (left > 0)
      "not checked: $left more talks, which are built together with the one "
          "that does not build",
  ];

  /// Prints it, writes the whole of it beside the pictures of each talk, and
  /// throws when there is a problem.
  void tell() {
    final texts = [
      if (folder != null) _folderText,
      for (final talk in talks) _textOf(talk, most: _most),
    ].nonNulls;
    for (final talk in talks) {
      _write(talk);
    }
    stdout.writeln(
      asked.json
          ? const JsonEncoder.withIndent("  ").convert(_json(talks))
          : texts.join("\n\n"),
    );
    if (_problems > 0) throw const CommandException.reported(1);
  }

  int get _problems => [
    ..._ofFolder,
    for (final talk in talks) ..._problemsOf(talk),
  ].where((finding) => finding.level == CheckLevel.problem).length;

  static List<CheckFinding> _problemsOf(TalkCheck talk) => [
    ...talk.findings,
    for (final (finding, _) in talk.earlier) finding,
  ].where((finding) => finding.level == CheckLevel.problem).toList();

  /// What there is to say of the folder, or null when that is nothing and a talk
  /// was asked for.
  String? get _folderText {
    final isAlone = asked.deck == null;
    if (_ofFolder.isEmpty && _unchecked.isEmpty && !isAlone) return null;
    final problems = _ofFolder
        .where((finding) => finding.level == CheckLevel.problem)
        .length;
    return [
      for (final finding in _ofFolder) finding.textWith(),
      ..._unchecked,
      if (isAlone)
        "Checked the folder ${folder!.root}: "
            "${problems == 0 ? "no problems" : problems.problems}."
            "${talks.isEmpty && left == 0 ? " No talk of it was looked at." : ""}"
      else if (problems > 0)
        "The folder has ${problems.problems}, which make${problems == 1 ? "s" : ""} "
            "this check fail.",
    ].join("\n");
  }

  String _textOf(TalkCheck talk, {int? most}) {
    int order(CheckFinding finding) => finding.level.index;
    final now = [...talk.findings.where((it) => order(it) == 0)];
    final old = [...talk.earlier.where((it) => order(it.$1) == 0)];
    final all = [
      for (final finding in now) finding.textWith(),
      for (final (finding, at) in old) finding.textWith(since: at.short),
      for (final finding in talk.findings)
        if (order(finding) > 0) finding.textWith(),
      if (most == null)
        for (final (finding, at) in talk.earlier)
          if (order(finding) > 0) finding.textWith(since: at.short),
    ];
    final looks = talk.findings.length - now.length;
    final problems = now.length + old.length;
    final more = most == null ? 0 : all.length - most;
    return [
      if (talks.length > 1) talk.name,
      for (final text in all.take(most ?? all.length)) text,
      if (more > 0) "and $more more, in ${p.relative(_reportOf(talk).path)}",
      if (all.isNotEmpty) "",
      ...talk.lines,
      if (problems + looks > 0)
        [
          "${[if (problems > 0) problems.problems, if (looks > 0) "$looks to look at"].join(", ")}.",
          if (talk.pictures.isNotEmpty)
            "Look at the picture before you say it is done.",
        ].join(" "),
    ].join("\n");
  }

  File _reportOf(TalkCheck talk) => File(
    p.join(
      folder?.root ?? TalksFolder.rootOf(),
      "build",
      DeckCommand.check.name,
      p.basenameWithoutExtension(talk.name),
      "${DeckReport.name}.txt",
    ),
  );

  void _write(TalkCheck talk) {
    final folder = _reportOf(talk).parent..createSync(recursive: true);
    DeckReport(
      text:
          "${[if (this.folder != null) ?_folderText, _textOf(talk)].join("\n\n")}\n",
      json: _json([talk]),
    ).write(folder);
  }

  Map<String, Object?> _json(List<TalkCheck> talks) => {
    "folder": [for (final finding in _ofFolder) finding.toJson()],
    "notChecked": _unchecked,
    "talks": {
      for (final talk in talks)
        talk.name: {
          "looked": talk.looked,
          "stages": talk.total,
          "findings": [
            for (final finding in talk.findings) finding.toJson(),
            for (final (finding, at) in talk.earlier)
              {...finding.toJson(), "since": at.toIso8601String()},
          ],
          "said": talk.lines,
          "pictures": talk.pictures,
        },
    },
  };
}
