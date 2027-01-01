/// Builds talks of this checkout into one static site, each in a folder of its
/// own, with a page in front that links to them:
///
///     dart run tool/build_site.dart <new folder> <talk>...
///         [--url <address>] [--landing <folder>]
///
/// `--url` is the address the site will have, so a shared link to a talk
/// shows its picture. `--landing` is a folder with the page in front: its
/// `index.html` and anything that needs. The line `<!-- talks -->` in it
/// becomes a card for each talk. Without one, `tool/site` is used.
library;

import "dart:convert";
import "dart:io";

const _slot = "<!-- talks -->";

Future<void> main(List<String> arguments) async {
  final rest = [...arguments];
  final url = _takeOption(rest, "--url");
  final checkout = File.fromUri(Platform.script).parent.parent.path;
  final landing = Directory(
    _takeOption(rest, "--landing") ?? "$checkout/tool/site",
  );
  if (rest.length < 2 || rest.any((argument) => argument.startsWith("--"))) {
    _fail(
      "Usage: dart run tool/build_site.dart <new folder> <talk>... "
      "[--url <address>] [--landing <folder>]",
    );
  }
  final [folder, ...talks] = rest;
  final site = Directory(folder);
  if (site.existsSync() && site.listSync().isNotEmpty) {
    _fail("$folder is not empty. Give a new folder for the site.");
  }
  if (!File("${landing.path}/index.html").existsSync()) {
    _fail("${landing.path} has no index.html.");
  }

  for (final talk in talks) {
    final build = await Process.start("$checkout/tool/presentor.sh", [
      checkout,
      "build",
      talk,
      "web",
      if (url != null) ...["--url", "${url.withSlash}$talk/"],
    ], mode: ProcessStartMode.inheritStdio);
    if (await build.exitCode != 0) _fail("$talk could not be built.");
    Directory("$checkout/build/apps/$talk/web").copyTo("$folder/$talk");
  }

  landing.copyTo(folder);
  final page = File("$folder/index.html");
  final cards = [for (final talk in talks) _card(folder, talk)];
  page.writeAsStringSync(
    page.readAsStringSync().replaceFirst(_slot, cards.join("\n      ")),
  );
  File("$folder/.nojekyll").createSync();
  stdout.writeln("The site is in $folder. Serve it with any web server.");
}

String _card(String site, String talk) {
  final manifest =
      jsonDecode(File("$site/$talk/manifest.json").readAsStringSync())
          as Map<String, Object?>;
  final name = manifest["name"]! as String;
  final description = manifest["description"];
  const escape = HtmlEscape();
  return [
    '<a class="talk" href="${escape.convert(talk)}/">',
    if (File("$site/$talk/preview.png").existsSync())
      '<img src="${escape.convert(talk)}/preview.png" alt="">',
    "<h2>${escape.convert(name)}</h2>",
    if (description is String && description.isNotEmpty)
      "<p>${escape.convert(description)}</p>",
    "</a>",
  ].join();
}

String? _takeOption(List<String> arguments, String name) {
  final at = arguments.indexOf(name);
  if (at < 0) return null;
  if (at + 1 >= arguments.length) _fail("$name needs a value.");
  arguments.removeAt(at);
  return arguments.removeAt(at);
}

Never _fail(String reason) {
  stderr.writeln(reason);
  exit(64);
}

extension on String {
  String get withSlash => endsWith("/") ? this : "$this/";
}

extension on Directory {
  void copyTo(String target) {
    Directory(target).createSync(recursive: true);
    for (final entry in listSync()) {
      final to =
          "$target/${entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty)}";
      switch (entry) {
        case Directory():
          entry.copyTo(to);
        case File():
          entry.copySync(to);
      }
    }
  }
}
