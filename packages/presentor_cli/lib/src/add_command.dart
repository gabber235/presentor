import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/workspace.dart";
import "package:presentor_timing/host.dart";
import "package:yaml_edit/yaml_edit.dart";

/// How to call `presentor add`.
const addUsage = """
presentor add <name>

Makes a talk called <name> in talks/<name> with a few first slides, in the
style of this folder, and puts it in the workspace and the launcher. Give a
path to put it elsewhere, such as talks/networking/routers.
""";

/// `presentor add <name>`: makes another talk in this folder.
///
/// Throws a [CommandException] when it cannot, and then leaves the folder as
/// it was.
Future<void> runAdd(List<String> arguments) async {
  if (arguments.askForHelp) {
    stdout.write(addUsage);
    return;
  }
  if (arguments.length != 1 || arguments.single.startsWith("-")) {
    throw const CommandException.usage("Name one talk.\n\n$addUsage");
  }
  final folder = TalksFolder.read(TalksFolder.rootOf());
  final launcher =
      folder.launcher ??
      (throw const CommandException.usage(
        "This folder has no launcher to put a talk in; presentor create makes "
        "a folder that has one.",
      ));
  final path = p.posix.normalize(arguments.single.replaceAll(r"\", "/"));
  final talkFolder = path.contains("/") ? path : "talks/$path";
  final name = p.posix.basename(talkFolder);
  if (p.posix.isAbsolute(talkFolder) || talkFolder.startsWith("..")) {
    throw CommandException.usage("$path is not a folder of ${folder.root}.");
  }
  final target = Directory(p.normalize(p.join(folder.root, talkFolder)));
  if (folder.packages.any((package) => package.name == name)) {
    throw CommandException.usage(
      'This folder has a package "$name" already; pick another name.',
    );
  }
  if (FileSystemEntity.typeSync(target.path) != FileSystemEntityType.notFound) {
    throw CommandException.usage(
      "${target.path} exists already; pick another name.",
    );
  }
  final FolderTemplate template;
  try {
    template = FolderTemplate(
      talk: name,
      talkFolder: talkFolder,
      framework: FolderFramework([
        launcher.path,
        for (final talk in folder.talks) talk.package.path,
      ], target: target.path),
    );
  } on ArgumentError catch (error) {
    throw CommandException.usage("The talk name $name ${error.message}.");
  }

  final before = {
    for (final path in [folder.root, launcher.path])
      File(p.join(path, "pubspec.yaml")): File(
        p.join(path, "pubspec.yaml"),
      ).readAsStringSync(),
  };
  try {
    writeFiles(folder.root, template.talkFiles);
    if (!Workspace.of(folder.root).folders.contains(target.path)) {
      final root = File(p.join(folder.root, "pubspec.yaml"));
      final editor = YamlEditor(root.readAsStringSync())
        ..appendToList(["workspace"], talkFolder);
      root.replaceWithString("$editor");
    }
    await generate(TalksFolder.read(folder.root));
  } on Object {
    for (final MapEntry(key: file, value: text) in before.entries) {
      file.replaceWithString(text);
    }
    if (target.existsSync()) target.deleteSync(recursive: true);
    rethrow;
  }
  stdout.writeln("""
Made ${p.relative(target.path)}. Its slides are in lib/$name.dart.

Next
  presentor run $name
""");
}
