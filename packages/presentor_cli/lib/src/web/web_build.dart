import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_cli/src/web/talk_page.dart";
import "package:presentor_cli/src/web/web_site.dart";
import "package:presentor_timing/host.dart";
import "package:yaml/yaml.dart";

/// The parts of `presentor build` that only a build for the web has: the
/// flags it adds and what it makes of the site Flutter built.
class WebBuild {
  WebBuild._(this.address, this.flags);

  /// Reads the flags of `presentor build <talk> web`: `--url <address>`, the
  /// address the site will have, is its own and every other flag is for
  /// `flutter build`.
  ///
  /// Throws a [CommandException] when the address is not one of the web, and
  /// for a folder to build into: the site is made and finished in its own.
  factory WebBuild.parse(Iterable<String> arguments) {
    final flags = [...arguments];
    if (flags.any((flag) => flag.startsWith(RegExp(r"-o|--output(=|$)")))) {
      throw const CommandException.usage(
        "presentor build takes no --output: the site is in "
        "build/apps/<talk>/web, a folder to copy to where you want it.",
      );
    }
    final at = flags.indexWhere(
      (flag) => flag == "--url" || flag.startsWith("--url="),
    );
    if (at < 0) return WebBuild._(null, flags);
    final flag = flags.removeAt(at);
    final value = flag != "--url"
        ? flag.substring("--url=".length)
        : at < flags.length
        ? flags.removeAt(at)
        : "";
    final address = Uri.tryParse(value);
    if (address == null ||
        address.host.isEmpty ||
        !const {"http", "https"}.contains(address.scheme)) {
      throw const CommandException.usage(
        "--url takes the address the talk will have, such as "
        "https://name.github.io/talk/",
      );
    }
    return WebBuild._(
      address.path.endsWith("/")
          ? address
          : address.replace(path: "${address.path}/"),
      flags,
    );
  }

  /// The address the site will have, or null when it was not given.
  final Uri? address;

  /// The flags for `flutter build web`.
  final List<String> flags;

  /// The flags for `flutter build web`. Unless [flags] decides otherwise,
  /// the site holds its drawing engine and fonts itself instead of asking
  /// Google for them, and Flutter does not also try whether the talk would
  /// build with wasm.
  List<String> get flutterFlags => [
    if (!flags.any((flag) => flag.endsWith("web-resources-cdn")))
      "--no-web-resources-cdn",
    if (!flags.any((flag) => flag.endsWith("wasm-dry-run")))
      "--no-wasm-dry-run",
    ...flags,
  ];

  /// The page of [talk], or of every talk of [launcher] without one. It
  /// draws the first slide, which can go on next to the build of the site.
  static Future<TalkPage> pageOf(WorkspacePackage launcher, Talk? talk) async =>
      talk == null ? const TalkPage(title: "Talks") : _drawn(launcher, talk);

  /// Brings the site in the folder [site] into the shape it is shared in, as
  /// [page]. The app it was built from is in the folder [app].
  void finish(String site, {required String app, required TalkPage page}) {
    final web = WebSite(site)
      ..trim()
      ..useSmallFonts(File(p.join(app, ".dart_tool", "package_config.json")))
      ..describe(page, address: address);
    if (!flags.any((flag) => flag.startsWith("--base-href"))) {
      web.openAnywhere();
    }
    if (page.picture case final picture?) File(picture).deleteSync();
    if (address == null && page.picture != null) {
      stdout.writeln(
        "Add --url <address> with the address the talk will have, so sites "
        "and chats show its picture with a link to it.",
      );
    }
  }

  /// The page of [talk], with its first slide drawn headless in [launcher],
  /// which knows its deck. When that fails the page only has the talk's name.
  static Future<TalkPage> _drawn(WorkspacePackage launcher, Talk talk) async {
    final work = Directory(p.join(launcher.path, "build", "talk_page"))
      ..createSync(recursive: true);
    final page = File(p.join(work.path, "${talk.id}_$pid.json"));
    final start = TestStart(launcher.path);
    final entry = File(p.join(work.path, "talk_page_${pid}_test.dart"));
    start.writeTest(
      entry,
      command: "build",
      imports:
          """
import "package:${launcher.name}/talks.g.dart";
import "package:presentor_test/presentor_test.dart";""",
      body:
          """
describeTalkPage(
    talks[${talk.id.asDartString}]!,
    page: ${page.path.asDartString},
  );""",
    );
    try {
      final code = await start.run(
        () => HostProgram.flutter().runHere([
          "test",
          p.relative(entry.path, from: launcher.path),
        ], folder: launcher.path),
      );
      if (code != 0) {
        stderr.writeln(
          "Warning: the first slide of ${talk.id} could not be drawn, so a "
          "link to it shows no picture.",
        );
        return TalkPage(title: talk.id, description: talk._description);
      }
      return TalkPage.fromJson(
        jsonDecode(page.readAsStringSync()) as Map<String, Object?>,
      ).describedAs(talk._description);
    } finally {
      for (final file in [entry, page]) {
        if (file.existsSync()) file.deleteSync();
      }
    }
  }
}

extension on Talk {
  /// What the talk's pubspec says it is about, or null when it does not.
  String? get _description {
    final pubspec = File(p.join(package.path, "pubspec.yaml"));
    return switch (loadYaml(pubspec.readAsStringSync())) {
      {"description": final String text} when text.trim().isNotEmpty => text,
      _ => null,
    };
  }
}
