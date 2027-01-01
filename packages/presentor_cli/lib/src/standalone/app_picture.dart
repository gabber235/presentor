import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";

/// The folder of the pictures its talks open with among the assets of an app,
/// where the launcher package looks for them.
const pictureFolder = "presentor_first_pictures";

/// What an app does where it has no picture to open a talk with.
const withoutPicture = "The app will show a solid color while 3D scenes load.";

/// The picture each talk with 3D opens with while that gets ready.
extension TalkPictures on TalksFolder {
  /// What stands for the app that is built now from each of [talks] with 3D
  /// with [flags], by id ([FirstPictureFile.stampOf]). A talk without 3D has no
  /// such picture, and so nothing here. Nor has any talk when the flags change
  /// the code in a way that is not known ([GivenFlags.areKnown]).
  Map<String, String> pictureStamps(List<Talk> talks, List<String> flags) => {
    if (flags.areKnown)
      for (final talk in talks)
        if (hasSpace(talk))
          talk.id: ?FirstPictureFile.stampOf(
            root,
            talk.id,
            defines: flags.defines,
          ),
  };

  /// The picture of each of [talks] that [stamps] names, by id. The one that
  /// `presentor run` or an earlier build left is taken when it is that of this
  /// app; otherwise one is made now, headless in [launcher] with [flags], the
  /// defines of the app.
  ///
  /// It says what it did, and for a talk that gets none why: the app shows a
  /// plain colour there. After [limit] by the clock it goes on without, as it
  /// does when anything goes wrong: no build stops for a picture. [opens] is
  /// the talk that the app opens straight into, if any: `presentor run` only
  /// makes a picture of this app when it does the same.
  Future<Map<String, File>> gatherPictures(
    WorkspacePackage launcher,
    List<Talk> talks,
    Map<String, String> stamps, {
    required List<String> flags,
    Talk? opens,
    Duration limit = const Duration(minutes: 10),
  }) async {
    final unknown = [
      for (final talk in talks)
        if (hasSpace(talk) && !stamps.containsKey(talk.id)) talk.id,
    ];
    for (final id in unknown) {
      _sayNone(
        id,
        "With these build settings, Presentor can't tell whether the picture "
        "would match the app.",
      );
    }
    if (stamps.isEmpty) {
      if (unknown.isNotEmpty) stdout.writeln(withoutPicture);
      return const {};
    }
    if (stamps.entries.any(
      (talk) => FirstPictureFile.of(root, talk.key).read()?.stamp != talk.value,
    )) {
      stdout.writeln(
        "Making opening pictures for 3D scenes. This can take up to "
        "${limit.inMinutes} minutes.",
      );
    }
    final (report, error) = await _makePictures(
      launcher,
      {
        for (final talk in talks)
          if (stamps[talk.id] case final stamp?)
            talk.id: {"studio": talk.studioFile, "stamp": stamp},
      },
      flags,
      limit,
    ).onError<Exception>((error, _) => (const <String, Object?>{}, "$error"));
    final pictures = <String, File>{};
    final missing = <String>[];
    for (final id in stamps.keys) {
      switch (report[id]) {
        case {"has": true, "said": final String said}:
          stdout.writeln("$id has 1 opening picture. $said");
          pictures[id] = FirstPictureFile.of(root, id).file;
        case {"has": false, "said": final String said}:
          _sayNone(id, said);
        case _:
          missing.add(id);
      }
    }
    if (missing.isNotEmpty && error != null) {
      stdout.writeln(
        "Presentor couldn't make the opening pictures for "
        "${missing.join(", ")}. $withoutPicture\n"
        "${error.trim()}\n"
        "Fix the error and build again to include the pictures.",
      );
      return pictures;
    }
    for (final id in missing) {
      _sayNone(id, "Presentor ran out of time to make this picture.");
    }
    if (pictures.length < stamps.length + unknown.length) {
      stdout.writeln(withoutPicture);
    }
    if (missing.isNotEmpty) {
      final run = ["presentor run", ?opens?.id].join(" ");
      stdout.writeln(
        "Open the talk with `$run`. Wait for the scene to load, then build "
        "again.",
      );
    }
    return pictures;
  }

  void _sayNone(String id, String reason) =>
      stdout.writeln("No opening picture for $id. $reason");

  /// What the run said of each of [talks], and the error that kept it from the
  /// others, or null when it ran out of time. It ends by itself just before it
  /// is stopped.
  Future<(Map<String, Object?>, String?)> _makePictures(
    WorkspacePackage launcher,
    Map<String, Object?> talks,
    List<String> flags,
    Duration limit,
  ) async {
    final work = Directory(p.join(launcher.path, "build", "first_pictures"))
      ..createSync(recursive: true);
    final report = File(p.join(work.path, "report_$pid.json"));
    final request = File(p.join(work.path, "request_$pid.json"));
    final start = TestStart(launcher.path);
    final path = jsonEncode(request.path).replaceAll(r"$", r"\$");
    final entry = File(p.join(work.path, "pictures_${pid}_test.dart"))
      ..writeAsStringSync("""
// Generated by `presentor build` for one run.
${TestStart.import}
import "package:${launcher.name}/talks.g.dart";
import "package:presentor_test/presentor_test.dart";

void main() {
  ${start.sign}
  runFirstPictures(talks, request: $path);
}
""");
    try {
      final flutter = HostProgram.flutter();
      final result = await flutter.found(
        () => start.run(() {
          request.writeAsStringSync(
            jsonEncode({
              "root": root,
              "library": libraryFile,
              "until": "${DateTime.now().add(limit * .95)}",
              "talks": talks,
              "report": report.path,
            }),
          );
          return flutter.runWithin(limit, [
            "test",
            ...spaceTestFlags,
            ...flags,
            p.relative(entry.path, from: launcher.path),
          ], folder: launcher.path);
        }),
      );
      return (
        report._report,
        result == null || result._ranOut
            ? null
            : "${result.stdout}${result.stderr}",
      );
    } finally {
      for (final file in [entry, request, report]) {
        if (file.existsSync()) file.deleteSync();
      }
    }
  }
}

extension on File {
  /// What it says of each talk, or nothing when it is not there or not whole.
  Map<String, Object?> get _report {
    try {
      final said = jsonDecode(readAsStringSync());
      return said is Map<String, Object?> ? said : const {};
    } on FormatException {
      return const {};
    } on FileSystemException {
      return const {};
    }
  }
}

extension on ProcessResult {
  bool get _ranOut => "$stdout".contains("TimeoutException");
}

/// The flags of `flutter run` and `flutter build`, and what of them reaches the
/// code of a talk.
extension GivenFlags on List<String> {
  static const _names = {
    "--dart-define",
    "--dart-define-from-file",
    "--flavor",
  };

  /// What the app of [talk], or of every talk, is really given: these flags,
  /// with the name of the talk, and each that reaches the code in the one form
  /// `--name=value`, a file with its full path, found from [folder]. The stamp,
  /// the picture and the build all take this list.
  List<String> givenTo(Talk? talk, String folder) => [
    if (talk != null) "--dart-define=TALK=${talk.id}",
    for (final flag in _written)
      switch (flag.split("=")) {
        ["--dart-define-from-file", ...final name] when name.isNotEmpty =>
          "--dart-define-from-file=${p.absolute(folder, name.join("="))}",
        _ => flag,
      },
  ];

  /// Those that reach the code, each as `--name=value`, for the run that makes
  /// the picture to get them too.
  List<String> get defines => [
    for (final flag in _written)
      if (_names.contains(flag.split("=").first)) flag,
  ];

  /// Whether [defines] is all that these flags change of the code. It is not
  /// with another main file, with flags for the compiler itself, or where a
  /// value is missing.
  bool get areKnown => _written.every(
    (flag) => _names.contains(flag.split("=").first)
        ? flag.contains("=")
        : flag != "-D" &&
              !flag.endsWith(".dart") &&
              !flag.startsWith("--extra-front-end-options"),
  );

  /// These flags with each that reaches the code as `--name=value`. One whose
  /// value is missing stays as it is, for Flutter to say so.
  List<String> get _written {
    final written = <String>[];
    final flags = iterator;
    while (flags.moveNext()) {
      final flag = flags.current;
      final name = flag == "-D" ? "--dart-define" : flag;
      if (_names.contains(name)) {
        written.add(flags.moveNext() ? "$name=${flags.current}" : flag);
      } else if (flag.startsWith("-D")) {
        written.add("--dart-define=${flag.substring(2)}");
      } else {
        written.add(flag);
      }
    }
    return written;
  }
}
