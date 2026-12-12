import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:test/test.dart";

void main() {
  late Directory root;
  late String launcher;

  setUp(() {
    root = Directory.systemTemp.createTempSync("built_app");
    launcher = p.join(root.path, "launcher");
  });
  tearDown(() => root.deleteSync(recursive: true));

  void write(String path, [String text = ""]) => File(p.join(launcher, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  BuiltApp app(String platform, {List<String> flags = const []}) => BuiltApp.of(
    platform: platform,
    launcher: "launcher",
    launcherPath: launcher,
    root: root.path,
    name: "starlink",
    flags: flags,
  )!;

  test(
    "a Linux bundle is copied with the executable named after the talk",
    () async {
      write("build/linux/x64/release/bundle/launcher", "binary");
      write("build/linux/x64/release/bundle/data/app.so");
      final built = app("linux");
      await built.copy();

      final to = p.join(root.path, "build", "apps", "starlink", "linux");
      expect(built.app, p.join(to, "starlink"));
      expect(File(built.app).readAsStringSync(), "binary");
      expect(File(p.join(to, "data", "app.so")).existsSync(), isTrue);
      expect(File(p.join(to, "launcher")).existsSync(), isFalse);
    },
  );

  test("a second build replaces the copy", () async {
    write("build/linux/x64/release/bundle/launcher");
    await app("linux").copy();
    final stale = File(
      p.join(root.path, "build", "apps", "starlink", "linux", "stale"),
    )..writeAsStringSync("");
    await app("linux").copy();
    expect(stale.existsSync(), isFalse);
  });

  test("the build mode picks the folder Flutter wrote", () async {
    write("build/linux/x64/debug/bundle/launcher", "debug");
    write("build/windows/x64/runner/Profile/launcher.exe", "profile");
    final debug = app("linux", flags: ["--debug"]);
    await debug.copy();
    expect(File(debug.app).readAsStringSync(), "debug");

    final windows = app("windows", flags: ["--profile"]);
    await windows.copy();
    expect(p.basename(windows.app), "starlink.exe");
    expect(File(windows.app).readAsStringSync(), "profile");
  });

  test("a macOS app bundle is renamed and keeps its links", () async {
    const products = "build/macos/Build/Products/Release";
    write("$products/Presentor.app/Contents/Frameworks/A/lib", "framework");
    Link(
      p.join(launcher, products, "Presentor.app/Contents/Frameworks/current"),
    ).createSync("A");
    final built = app("macos");
    await built.copy();

    expect(p.basename(built.app), "starlink.app");
    final link = Link(p.join(built.app, "Contents/Frameworks/current"));
    expect(link.existsSync(), isTrue);
    expect(link.targetSync(), "A");
  }, testOn: "!windows");

  test("the web build is copied as a folder", () async {
    write("build/web/index.html", "page");
    final built = app("web");
    await built.copy();
    expect(File(p.join(built.app, "index.html")).readAsStringSync(), "page");
  });

  test("mobile builds stay where Flutter puts them", () {
    expect(
      BuiltApp.of(
        platform: "apk",
        launcher: "launcher",
        launcherPath: launcher,
        root: root.path,
        name: "starlink",
        flags: const [],
      ),
      isNull,
    );
  });
}
