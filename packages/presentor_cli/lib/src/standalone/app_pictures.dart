import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The pictures an app carries of one talk: what its 3D shows first, until it
/// is ready.
class AppPictures {
  /// The pictures in [files], by their look, made from the sources [stamp]
  /// stands for.
  const AppPictures(this.stamp, this.files);

  /// What stands for the sources of the app.
  final String stamp;

  /// Each picture, by what it shows.
  final Map<String, File> files;

  /// The folder of the pictures among the assets of an app, where the launcher
  /// package looks for it.
  static const folder = "presentor_first_pictures";

  /// Writes them into the folder [out].
  void writeInto(String out) {
    Directory(out).createSync(recursive: true);
    final names = <String, String>{};
    for (final (index, MapEntry(key: look, value: file))
        in files.entries.indexed) {
      names[look] = "$index.png";
      file.copySync(p.join(out, names[look]));
    }
    File(p.join(out, FirstPictureIndex.file)).writeAsStringSync(
      jsonEncode(FirstPictureIndex(stamp: stamp, files: names)),
    );
  }

  /// The pictures of every one of [talks] in [folder] with 3D, by id. Those
  /// that `presentor run` or an earlier build left and that are still true are
  /// taken as they are; the others are made now, headless in [launcher].
  ///
  /// It says what it did. When pictures cannot be made the app shows a plain
  /// colour there, and it says that too.
  static Future<Map<String, AppPictures>> gather(
    TalksFolder folder,
    WorkspacePackage launcher,
    List<Talk> talks,
  ) async {
    final stamps = folder.firstPictureStamps(talks);
    if (stamps.isEmpty) return const {};
    final before = {
      for (final id in stamps.keys)
        id: FirstPictureFolder.of(folder.root, id).stamp,
    };
    if (stamps.entries.any((talk) => before[talk.key] != talk.value)) {
      stdout.writeln(
        "Making the pictures that 3D opens with. This can take up to ten "
        "minutes, as it is done without the graphics card.",
      );
    }
    final Map<String, Object?> report;
    try {
      report = await _make(folder, launcher, {
        for (final talk in talks)
          if (stamps[talk.id] case final stamp?)
            talk.id: {"studio": talk.studioFile, "stamp": stamp},
      });
    } on CommandException catch (error) {
      stderr.writeln(
        "Warning: the pictures that 3D opens with could not be made, so the "
        "app shows a plain colour until its 3D is ready.\n$error",
      );
      return const {};
    }
    final pictures = <String, AppPictures>{};
    for (final MapEntry(key: id, value: stamp) in stamps.entries) {
      final made = report[id]! as Map<String, Object?>;
      final looks = (made["looks"]! as List).cast<String>();
      final kept = FirstPictureFolder.of(folder.root, id);
      final files = {
        for (final look in looks) look: ?kept.find(look, stamp: stamp),
      };
      stdout.writeln(
        _said(
          id,
          files.length,
          made["made"]! as int,
          before: before[id],
          stamp: stamp,
        ),
      );
      final problems = made["problems"]! as List;
      for (final problem in problems) {
        stderr.writeln("Warning: $id has no picture to open with at $problem");
      }
      if (problems.isNotEmpty) {
        stderr.writeln(
          "The app shows a plain colour there. Presenting the talk once with "
          "presentor run $id keeps these pictures too, for the next build.",
        );
      }
      pictures[id] = AppPictures(stamp, files);
    }
    return pictures;
  }

  static String _said(
    String id,
    int count,
    int made, {
    required String? before,
    required String stamp,
  }) {
    final why = before == null
        ? "there were none yet"
        : before != stamp
        ? "the talk has changed since the last ones"
        : "nobody saw those yet";
    final news = made == 0
        ? "all still up to date"
        : "$made made now, since $why";
    return "Pictures $id opens its 3D with: $count, $news";
  }

  static Future<Map<String, Object?>> _make(
    TalksFolder folder,
    WorkspacePackage launcher,
    Map<String, Object?> talks,
  ) async {
    final work = Directory(p.join(launcher.path, "build", "first_pictures"))
      ..createSync(recursive: true);
    final report = File(p.join(work.path, "report_$pid.json"));
    final request = File(p.join(work.path, "request_$pid.json"))
      ..writeAsStringSync(
        jsonEncode({
          "root": folder.root,
          "library": folder.libraryFile,
          "talks": talks,
          "report": report.path,
        }),
      );
    final path = jsonEncode(request.path).replaceAll(r"$", r"\$");
    final entry = File(p.join(work.path, "pictures_${pid}_test.dart"))
      ..writeAsStringSync("""
// Generated by `presentor build` for one run.
import "package:${launcher.name}/talks.g.dart";
import "package:presentor_test/presentor_test.dart";

void main() => runFirstPictures(talks, request: $path);
""");
    try {
      await HostProgram.flutter().output([
        "test",
        ...spaceTestFlags,
        p.relative(entry.path, from: launcher.path),
      ], launcher.path);
      return jsonDecode(report.readAsStringSync()) as Map<String, Object?>;
    } finally {
      for (final file in [entry, request, report]) {
        if (file.existsSync()) file.deleteSync();
      }
    }
  }
}

/// What the pictures of the first moments of 3D are made from.
extension FirstPictureStamps on TalksFolder {
  /// What stands for the sources of each of [talks] with 3D, by id. A talk
  /// without it has no such pictures, and so nothing here.
  Map<String, String> firstPictureStamps(List<Talk> talks) => {
    for (final talk in talks)
      if (hasSpace(talk)) talk.id: ?FirstPictureFolder.stampOf(root, talk.id),
  };
}
