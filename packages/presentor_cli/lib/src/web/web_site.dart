import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/web/talk_page.dart";

/// What `flutter build web` made, in the folder [path], brought into the
/// shape a talk is shared in: it opens from any folder of any host, holds
/// only the files a browser asks for, and says which talk it is.
class WebSite {
  /// The site in the folder [path].
  const WebSite(this.path);

  /// The folder of the site.
  final String path;

  /// The picture of the first slide that a shared link shows.
  static const picture = "preview.png";

  File _file(String name) => File(p.joinAll([path, ...p.posix.split(name)]));

  /// Has the page look for its files next to itself, so the site opens from
  /// the folder it is put in, such as a project page of GitHub Pages.
  void openAnywhere() => _edit(
    "index.html",
    (page) => page.replaceFirst(_base, '<base href="./">'),
  );

  static final _base = RegExp(r"""<base\s+href=["'][^"']*["']\s*/?>""");

  /// Deletes what no browser asks this site for: debug symbols, source maps,
  /// the drawing engines another kind of build uses, and the player of a
  /// package the page never loads.
  void trim() {
    final wasm = _file("main.dart.wasm").existsSync();
    final page = _file("index.html").readAsStringSync();
    for (final file in Directory(
      path,
    ).listSync(recursive: true).whereType<File>()) {
      final name = p.posix.joinAll(p.split(p.relative(file.path, from: path)));
      final unused =
          name.endsWith(".symbols") ||
          name.endsWith(".js.map") ||
          name == ".last_build_id" ||
          !wasm && _otherEngines.hasMatch(name) ||
          name.startsWith(_soloud) && !page.contains(_soloud);
      if (unused) file.deleteSync();
    }
    for (final folder in Directory(
      path,
    ).listSync(recursive: true).whereType<Directory>().toList().reversed) {
      if (folder.listSync().isEmpty) folder.deleteSync();
    }
  }

  static const _soloud = "assets/packages/flutter_soloud/web/";
  static final _otherEngines = RegExp(
    "^canvaskit/(skwasm|wimp|webparagraph/|experimental_webparagraph/)",
  );

  /// Has the site use the `.woff2` next to a font of a package where there is
  /// one, which is a third of the size. The file [packageConfig] says where
  /// each package is.
  void useSmallFonts(File packageConfig) {
    final manifest = _file("assets/FontManifest.json");
    if (!manifest.existsSync() || !packageConfig.existsSync()) return;
    final packages = _packagesOf(packageConfig);
    final families = jsonDecode(manifest.readAsStringSync()) as List<Object?>;
    for (final family in families.cast<Map<String, Object?>>()) {
      for (final font
          in (family["fonts"]! as List).cast<Map<String, Object?>>()) {
        final asset = font["asset"]! as String;
        final name = p.posix.setExtension(asset, ".woff2");
        final small = name == asset ? null : _smallOf(asset, packages);
        if (small == null) continue;
        small.copySync(_file("assets/$name").path);
        final large = _file("assets/$asset");
        if (large.existsSync()) large.deleteSync();
        font["asset"] = name;
      }
    }
    manifest.writeAsStringSync(jsonEncode(families));
  }

  static Map<String, String> _packagesOf(File config) {
    final json = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
    return {
      for (final package
          in (json["packages"]! as List).cast<Map<String, Object?>>())
        package["name"]! as String: config.absolute.uri
            .resolve("${package["rootUri"]! as String}/")
            .toFilePath(),
    };
  }

  static File? _smallOf(String asset, Map<String, String> packages) {
    final [first, ...rest] = p.posix.split(asset);
    if (first != "packages" || rest.length < 2) return null;
    final root = packages[Uri.decodeComponent(rest.first)];
    if (root == null) return null;
    final name = p.setExtension(
      p.joinAll(rest.skip(1).map(Uri.decodeComponent)),
      ".woff2",
    );
    return [
      File(p.join(root, name)),
      File(p.join(root, "lib", name)),
    ].where((file) => file.existsSync()).firstOrNull;
  }

  /// Writes [talk] into the page: its name in the tab, on a home screen and
  /// while it opens, and its name, description and first slide where the
  /// link is shared. Sites that show links need the whole address of the
  /// picture, so give the [address] the site will have when it is known.
  void describe(TalkPage talk, {Uri? address}) {
    if (talk.picture case final path?) {
      File(path).copySync(_file(picture).path);
    }
    _edit("index.html", (page) => _described(page, talk, address));
    _edit("manifest.json", (text) => _manifest(text, talk));
  }

  static String _described(String page, TalkPage talk, Uri? address) {
    final title = _escaped(talk.title);
    final description = switch (talk.description) {
      final text? => _escaped(text),
      null => null,
    };
    final shared = talk.picture == null
        ? null
        : "${address?.resolve(picture) ?? picture}";
    final tags = {
      "og:type": "website",
      "og:title": title,
      "og:description": ?description,
      "og:url": ?address?.toString(),
      "og:image": ?shared,
      if (shared != null) "og:image:alt": title,
    };
    final named = {
      "twitter:card": shared == null ? "summary" : "summary_large_image",
    };
    final added = [
      for (final MapEntry(:key, :value) in tags.entries)
        if (!page.contains('property="$key"'))
          '  <meta property="$key" content="$value">',
      for (final MapEntry(:key, :value) in named.entries)
        if (!page.contains('name="$key"'))
          '  <meta name="$key" content="$value">',
    ];
    return page
        .replaceFirst(
          RegExp("<title>[^<]*</title>"),
          ["<title>$title</title>", ...added].join("\n"),
        )
        ._withMeta("apple-mobile-web-app-title", title)
        ._withMeta("description", description)
        ._withThemeColor("light", talk.light?.paper)
        ._withThemeColor("dark", talk.dark?.paper)
        ._withColors(talk.light, talk.dark);
  }

  static String _manifest(String text, TalkPage talk) {
    final manifest = jsonDecode(text) as Map<String, Object?>;
    final color = talk.dark?.paper ?? "#11151c";
    return const JsonEncoder.withIndent("  ").convert({
      ...manifest..remove("description"),
      "name": talk.title,
      "short_name": talk.title,
      "description": ?talk.description,
      "id": "./",
      "start_url": "./",
      "scope": "./",
      "orientation": "any",
      "background_color": color,
      "theme_color": color,
    });
  }

  void _edit(String name, String Function(String text) change) {
    final file = _file(name);
    if (!file.existsSync()) return;
    file.writeAsStringSync(change(file.readAsStringSync()));
  }

  static String _escaped(String text) =>
      const HtmlEscape(HtmlEscapeMode.attribute).convert(text).trim();
}

extension on String {
  String _withMeta(String name, String? content) => content == null
      ? this
      : replaceFirstMapped(
          RegExp("(<meta\\s+name=\"$name\"\\s+content=)\"[^\"]*\""),
          (match) => '${match[1]}"$content"',
        );

  String _withThemeColor(String mode, String? color) => color == null
      ? this
      : replaceFirst(
          RegExp('<meta name="theme-color"[^>]*color-scheme: $mode[^>]*>'),
          '<meta name="theme-color" content="$color" '
          'media="(prefers-color-scheme: $mode)">',
        );

  String _withColors(PageColors? light, PageColors? dark) {
    if (light == null || dark == null) return this;
    String rule(PageColors colors) =>
        ":root { --paper: ${colors.paper}; --ink: ${colors.ink}; "
        "--accent: ${colors.accent}; }";
    return replaceFirst(
      RegExp('<style id="colors">.*?</style>', dotAll: true),
      '<style id="colors">\n    ${rule(light)}\n'
      "    @media (prefers-color-scheme: dark) { ${rule(dark)} }\n"
      "  </style>",
    );
  }
}
