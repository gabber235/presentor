import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/web/talk_page.dart";
import "package:presentor_cli/src/web/web_build.dart";
import "package:presentor_cli/src/web/web_site.dart";
import "package:test/test.dart";

void main() {
  late Directory root;
  late WebSite site;

  File fileOf(String path) => File(p.join(root.path, path));
  void write(String path, [String text = ""]) => fileOf(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);
  String read(String path) => fileOf(path).readAsStringSync();
  bool has(String path) => fileOf(path).existsSync();

  setUp(() {
    root = Directory.systemTemp.createTempSync("web_site");
    addTearDown(() => root.deleteSync(recursive: true));
    site = WebSite(p.join(root.path, "site"));
    write(
      "site/index.html",
      File(
        "../../apps/launcher/web/index.html",
      ).readAsStringSync().replaceFirst(r"$FLUTTER_BASE_HREF", "/"),
    );
    write(
      "site/manifest.json",
      File("../../apps/launcher/web/manifest.json").readAsStringSync(),
    );
  });

  test("a site finds its files in whatever folder it is put", () {
    site.openAnywhere();
    expect(
      read("site/index.html"),
      contains('<base href="./">'),
      reason: "The page looks next to itself, not at the root of the host",
    );
  });

  test("a site leaves out what no browser asks for", () {
    for (final name in [
      "flutter.js.map",
      "canvaskit/canvaskit.wasm",
      "canvaskit/canvaskit.js.symbols",
      "canvaskit/chromium/canvaskit.wasm",
      "canvaskit/skwasm.wasm",
      "canvaskit/wimp.js",
      "canvaskit/webparagraph/canvaskit.wasm",
      "assets/packages/flutter_soloud/web/worker.dart.js",
      "assets/packages/shown/web/player.js",
    ]) {
      write("site/$name");
    }
    site.trim();
    expect(
      [
        for (final file in Directory(
          site.path,
        ).listSync(recursive: true).whereType<File>())
          p.posix.joinAll(p.split(p.relative(file.path, from: site.path))),
      ],
      unorderedEquals([
        "index.html",
        "manifest.json",
        "canvaskit/canvaskit.wasm",
        "canvaskit/chromium/canvaskit.wasm",
        "assets/packages/shown/web/player.js",
      ]),
      reason: "Only the drawing engine this build uses stays",
    );
    expect(
      Directory(p.join(site.path, "canvaskit", "webparagraph")).existsSync(),
      isFalse,
      reason: "No empty folder stays behind",
    );
  });

  test("a site built with wasm keeps the engine it draws with", () {
    write("site/main.dart.wasm");
    write("site/canvaskit/skwasm.wasm");
    site.trim();
    expect(
      has("site/canvaskit/skwasm.wasm"),
      isTrue,
      reason: "A wasm build draws with skwasm",
    );
  });

  test("a font with a small copy next to it is swapped for that", () {
    write("package/fonts/Big Sans.ttf", "large");
    write("package/fonts/Big Sans.woff2", "small");
    write("app/.dart_tool/package_config.json", """
{"packages": [{"name": "looks", "rootUri": "../../package"}]}
""");
    const big = "packages/looks/fonts/Big%20Sans.ttf";
    const other = "packages/looks/fonts/Other.ttf";
    write("site/assets/$big", "large");
    write("site/assets/$other", "other");
    write(
      "site/assets/FontManifest.json",
      jsonEncode([
        {
          "family": "Big",
          "fonts": [
            {"asset": big},
            {"asset": other, "style": "italic"},
          ],
        },
      ]),
    );
    site.useSmallFonts(fileOf("app/.dart_tool/package_config.json"));
    expect(
      jsonDecode(read("site/assets/FontManifest.json")),
      [
        {
          "family": "Big",
          "fonts": [
            {"asset": "packages/looks/fonts/Big%20Sans.woff2"},
            {"asset": other, "style": "italic"},
          ],
        },
      ],
      reason: "The page asks for the small file, and keeps a font without one",
    );
    expect(
      read("site/assets/packages/looks/fonts/Big%20Sans.woff2"),
      "small",
      reason: "The small file is there to be asked for",
    );
    expect(has("site/assets/$big"), isFalse, reason: "The large one is gone");
  });

  test("a font that is small already stays", () {
    const small = "packages/looks/fonts/Small.woff2";
    write("package/fonts/Small.woff2", "small");
    write("app/.dart_tool/package_config.json", """
{"packages": [{"name": "looks", "rootUri": "../../package"}]}
""");
    write("site/assets/$small", "small");
    final fonts = jsonEncode([
      {
        "family": "Small",
        "fonts": [
          {"asset": small},
        ],
      },
    ]);
    write("site/assets/FontManifest.json", fonts);
    site.useSmallFonts(fileOf("app/.dart_tool/package_config.json"));
    expect(
      [read("site/assets/FontManifest.json"), has("site/assets/$small")],
      [fonts, true],
      reason: "The page still asks for it",
    );
  });

  test("a page says which talk it is and shows its first slide", () {
    write("first.png", "picture");
    site.describe(
      TalkPage(
        title: 'Queues & "flow"',
        description: "How a satellite network waits.",
        light: const PageColors(
          paper: "#ffffff",
          ink: "#000000",
          accent: "#ff0000",
        ),
        dark: const PageColors(
          paper: "#101010",
          ink: "#eeeeee",
          accent: "#00ff00",
        ),
        picture: fileOf("first.png").path,
      ),
      address: Uri.parse("https://example.org/talks/flow/"),
    );
    final page = read("site/index.html");
    for (final part in [
      "<title>Queues &amp; &quot;flow&quot;</title>",
      'property="og:title" content="Queues &amp; &quot;flow&quot;"',
      'property="og:description" content="How a satellite network waits."',
      'name="description" content="How a satellite network waits."',
      'property="og:url" content="https://example.org/talks/flow/"',
      'property="og:image" '
          'content="https://example.org/talks/flow/preview.png"',
      'name="twitter:card" content="summary_large_image"',
      'content="#ffffff" media="(prefers-color-scheme: light)"',
      "--paper: #101010",
    ]) {
      expect(page, contains(part), reason: "A shared link needs $part");
    }
    expect(read("site/preview.png"), "picture", reason: "The picture is there");
    expect(
      jsonDecode(read("site/manifest.json")),
      allOf(
        containsPair("name", 'Queues & "flow"'),
        containsPair("orientation", "any"),
        containsPair("background_color", "#101010"),
        containsPair("start_url", "./"),
      ),
      reason: "On a home screen it is the talk, held any way up",
    );
  });

  test("tags the presenter wrote in the page stay as they are", () {
    write(
      "site/index.html",
      '<title>x</title><meta property="og:title" content="Mine">',
    );
    site.describe(const TalkPage(title: "Talk"));
    expect(
      RegExp("og:title").allMatches(read("site/index.html")),
      hasLength(1),
      reason: "The page does not say its title twice",
    );
    expect(
      read("site/index.html"),
      contains('content="Mine"'),
      reason: "The presenter's own wins",
    );
  });

  group("the flags of a web build", () {
    test("leave the address out of what Flutter gets", () {
      final web = WebBuild.parse(["--url", "https://a.org/talk", "--profile"]);
      expect(
        "${web.address}",
        "https://a.org/talk/",
        reason: "The address is a folder",
      );
      expect(web.flutterFlags, [
        "--no-web-resources-cdn",
        "--no-wasm-dry-run",
        "--profile",
      ], reason: "The site holds its engine and fonts itself");
    });

    test("keep the presenter's choice of where the engine comes from", () {
      expect(
        WebBuild.parse(["--web-resources-cdn"]).flutterFlags,
        allOf(
          contains("--web-resources-cdn"),
          isNot(contains("--no-web-resources-cdn")),
        ),
        reason: "An own choice is not overruled",
      );
    });

    for (final arguments in [
      ["--output", "site"],
      ["--output=site"],
      ["-o", "site"],
      ["-osite"],
      ["--profile", "-o=site"],
    ]) {
      test("refuse $arguments, since the site has a place", () {
        expect(
          () => WebBuild.parse(arguments),
          throwsA(
            isA<CommandException>().having(
              (error) => error.message,
              "message",
              contains("build/apps"),
            ),
          ),
          reason: "An older site would be copied as if it were the new one",
        );
      });
    }

    test("refuse an address that is not one", () {
      for (final arguments in [
        ["--url"],
        ["--url", "talk"],
        ["--url=ftp://a.org"],
      ]) {
        expect(
          () => WebBuild.parse(arguments),
          throwsA(isA<CommandException>()),
          reason: "$arguments has no address of the web",
        );
      }
    });
  });
}
