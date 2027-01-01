import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create/runner_files.dart";
import "package:presentor_cli/src/create/runner_icons.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/runner_sync.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/version.dart";
import "package:test/test.dart";
import "package:yaml/yaml.dart";

/// Where [PathFramework] finds the checkout at `/src/presentor`, which
/// starts with a drive on Windows.
final _checkout = p.normalize(p.absolute("/src/presentor"));

void main() {
  group("CreateRequest", () {
    test("reads the folder and every option", () {
      final request = CreateRequest.parse([
        "talks",
        "--style",
        "ember",
        "--background=paper",
        "--talk=intro_talk",
        "--framework",
        "/src/presentor",
      ]);
      expect(
        request.folder,
        "talks",
        reason: "the bare argument is the folder",
      );
      expect(request.colors, "ember", reason: "--style names the colours");
      expect(
        request.background,
        "paper",
        reason: "--background=paper uses the = form",
      );
      expect(request.talk, "intro_talk", reason: "--talk names the first talk");
      expect(
        request.framework,
        isA<PathFramework>().having((it) => it.root, "root", _checkout),
        reason: "--framework depends on a checkout by path",
      );
    });

    test("defaults to sky on sky, my_talk and the published versions", () {
      final request = CreateRequest.parse(["talks"]);
      expect(request.colors, "sky", reason: "sky is the default preset");
      expect(
        request.background,
        "sky",
        reason: "new folders get the sky background",
      );
      expect(request.talk, "my_talk", reason: "my_talk is the default talk");
      expect(
        request.framework,
        isA<HostedFramework>(),
        reason: "without a source the folder asks pub.dev",
      );
    });

    test("reads a git source with a ref", () {
      final request = CreateRequest.parse([
        "talks",
        "--framework-git",
        "https://example.com/presentor.git#v2",
      ]);
      expect(
        request.framework,
        isA<GitFramework>()
            .having((it) => it.url, "url", "https://example.com/presentor.git")
            .having((it) => it.ref, "ref", "v2"),
        reason: "the part after # is the ref",
      );
    });

    for (final (arguments, why) in [
      (<String>[], "no folder"),
      (["a", "b"], "two folders"),
      (["a", "--style", "neon"], "an unknown style"),
      (["a", "--background", "stars"], "an unknown background"),
      (["a", "--talk", "My-Talk"], "a talk name that is no package name"),
      (["a", "--talk"], "an option without a value"),
      (["a", "--colour", "sky"], "an unknown option"),
      (["a", "--framework", "x", "--framework-git", "y"], "two sources"),
    ]) {
      test("refuses $why", () {
        expect(
          () => CreateRequest.parse(arguments),
          throwsFormatException,
          reason: "$arguments has $why",
        );
      });
    }
  });

  group("FolderTemplate", () {
    final template = FolderTemplate(
      talk: "intro_talk",
      colors: "ocean",
      framework: PathFramework("/src/presentor"),
    );
    final files = template.files;
    Map<Object?, Object?> yaml(String path) =>
        loadYaml(files[path]!) as YamlMap;

    test("names the deck and title from the talk", () {
      expect(
        template.deck,
        "introTalkDeck",
        reason: "the deck is the talk name in camel case",
      );
      expect(
        template.title,
        "Intro Talk",
        reason: "the title is the talk name in words",
      );
    });

    test("makes a workspace of the launcher and the talk", () {
      final root = yaml("pubspec.yaml");
      expect(root["workspace"], [
        "launcher",
        "talks/intro_talk",
      ], reason: "the workspace lists the launcher and the first talk");
      expect(
        (root["environment"]! as Map)["flutter"],
        FolderTemplate.flutterVersion,
        reason: "the folder pins a Flutter range",
      );
      expect(
        root["presentor"],
        {
          "style": {"colors": "ocean", "background": "sky"},
        },
        reason: "the root holds the folder's style, sky background by default",
      );
      for (final member in ["launcher", "talks/intro_talk"]) {
        expect(
          yaml("$member/pubspec.yaml")["resolution"],
          "workspace",
          reason: "$member resolves with the workspace",
        );
        expect(
          files,
          contains("$member/analysis_options.yaml"),
          reason: "$member follows the folder's lints",
        );
      }
      expect(
        files,
        containsPair(".gitignore", contains("build/")),
        reason: "build output stays out of git",
      );
    });

    test("writes a paper background when asked", () {
      final paper = FolderTemplate(
        talk: "intro_talk",
        background: "paper",
        framework: const HostedFramework(),
      );
      expect(
        paper.files["pubspec.yaml"],
        contains("background: paper"),
        reason: "the chosen background goes in the root style",
      );
    });

    test("marks the launcher and the talk for the presentor command", () {
      final launcher = yaml("launcher/pubspec.yaml");
      expect(launcher["presentor"], {
        "launcher": true,
      }, reason: "presentor finds the launcher by this flag");
      expect((launcher["dependencies"]! as Map)["intro_talk"], {
        "path": "../talks/intro_talk",
      }, reason: "the launcher already knows the first talk");
      expect(yaml("talks/intro_talk/pubspec.yaml")["presentor"], {
        "deck": "introTalkDeck",
      }, reason: "presentor finds the talk by its deck");
      expect(
        files["launcher/lib/main.dart"],
        contains("void main() => runLauncher(talks);"),
        reason: "the launcher's entry is one call",
      );
    });

    test("the starter deck reads the generated style and has a test", () {
      final library = files["talks/intro_talk/lib/intro_talk.dart"]!;
      expect(
        library,
        contains('import "package:intro_talk/style.g.dart";'),
        reason: "the deck imports the generated style",
      );
      expect(
        library,
        contains("final introTalkDeck = Deck("),
        reason: "the deck has the name the pubspec gives",
      );
      expect(
        library,
        contains("colors: talkColors,"),
        reason: "the deck takes the folder's colours",
      );
      expect(
        library,
        contains("background: talkBackground,"),
        reason: "the deck takes the folder's background",
      );
      for (final template in [
        "SplashScreenSlide",
        "ContentSlide",
        "ClosingSlide",
      ]) {
        expect(
          library,
          contains("extends $template "),
          reason: "uses $template",
        );
      }
      final slides = RegExp(r"extends \w*Slide ").allMatches(library).length;
      expect(
        (
          "ref.say(".allMatches(library).length,
          "ref.plan(".allMatches(library).length,
        ),
        (slides, slides),
        reason: "every slide should say something and plan its time",
      );
      expect(
        library,
        contains("tokens.numbers"),
        reason: "the figure uses the numbers style",
      );
      expect(
        files["talks/intro_talk/test/intro_talk_test.dart"],
        contains("introTalkDeck.testLintAtRest()"),
        reason: "the talk comes with a lint test",
      );
    });

    test("writes the runner files over flutter create's", () {
      for (final path in runnerFiles.keys) {
        expect(
          files["launcher/$path"],
          contains("Managed by Presentor"),
          reason: "$path says Presentor manages it",
        );
      }
    });

    test("gets no trace of 3D before a talk draws in it", () {
      for (final MapEntry(key: path, value: text) in files.entries) {
        if (!path.startsWith("launcher/") || path.endsWith(".md")) continue;
        expect(
          text,
          isNot(contains(RegExp("flutter_?gpu|amd_", caseSensitive: false))),
          reason: "$path is what a folder with flat talks needs",
        );
      }
    });

    test("refuses a talk name the folder uses itself", () {
      for (final name in ["launcher", "presentor", "talks_folder", "class"]) {
        expect(
          () => FolderTemplate(talk: name, framework: const HostedFramework()),
          throwsArgumentError,
          reason: "$name clashes",
        );
      }
    });

    test("writeFiles makes the folders it needs", () {
      final dir = Directory.systemTemp.createTempSync("create");
      addTearDown(() => dir.deleteSync(recursive: true));
      writeFiles(dir.path, {"a/b/c.txt": "c"});
      expect(
        File("${dir.path}/a/b/c.txt").readAsStringSync(),
        "c",
        reason: "the file lands below folders made for it",
      );
    });
  });

  group("FrameworkSource", () {
    test("hosted depends on the published version", () {
      expect(
        const HostedFramework().dependency("presentor_launcher"),
        "  presentor_launcher: ^$cliVersion\n",
        reason: "hosted packages ask for the version of this command line",
      );
    });

    test("path points into the checkout", () {
      final source = PathFramework("/src/presentor/");
      expect(
        source.dependency("presentor"),
        contains("path: $_checkout\n"),
        reason: "presentor is the checkout's root",
      );
      expect(
        source.dependency("presentor_test"),
        contains("path: ${p.join(_checkout, "packages", "presentor_test")}\n"),
        reason: "the other packages live under packages/",
      );
    });

    test("git names the ref and the package folder", () {
      const source = GitFramework("https://example.com/p.git", "main");
      expect(loadYaml(source.dependency("presentor_launcher")), {
        "presentor_launcher": {
          "git": {
            "url": "https://example.com/p.git",
            "ref": "main",
            "path": "packages/presentor_launcher",
          },
        },
      }, reason: "a package below the root needs its path");
      expect(loadYaml(const GitFramework("u").dependency("presentor")), {
        "presentor": {
          "git": {"url": "u"},
        },
      }, reason: "the root package needs no path and no ref");
    });

    test("a checkout or git overrides every package, hosted none", () {
      final overrides = loadYaml(
        PathFramework("/src/presentor").overrides,
      )["dependency_overrides"];
      expect(
        (overrides as YamlMap).keys,
        unorderedEquals([
          "presentor",
          "presentor_launcher",
          "presentor_test",
          "presentor_cli",
          "presentor_studio",
          "presentor_timing",
          "presentor_video",
        ]),
        reason:
            "the packages depend on each other by version, so each must "
            "come from the checkout too",
      );
      expect(overrides["presentor_cli"], {
        "path": p.join(_checkout, "packages", "presentor_cli"),
      }, reason: "presentor_test's own dependency points into the checkout");
      expect(
        const HostedFramework().overrides,
        isEmpty,
        reason: "published packages resolve from pub.dev as they are",
      );
    });
  });

  group("TalkStyle", () {
    test("a talk overrides the folder key by key", () {
      final style = TalkStyle.plain
          .merge({"colors": "ocean", "background": "sky"}, where: "root")
          .merge({"colors": "ember"}, where: "talk");
      expect(style.colors, "ember", reason: "the talk's colours win");
      expect(
        style.background,
        "sky",
        reason: "a key the talk leaves out comes from the folder",
      );
      expect(
        TalkStyle.plain
            .merge({"colors": "ocean"}, where: "root")
            .merge(null, where: "talk")
            .colors,
        "ocean",
        reason: "a talk without style inherits the folder's",
      );
    });

    test("a folder without background keeps paper", () {
      expect(
        TalkStyle.plain.merge({"colors": "ocean"}, where: "root").background,
        "paper",
        reason: "folders made before the key existed must look the same",
      );
    });

    test("says what is wrong", () {
      for (final (section, why) in [
        ({"colors": "neon"}, "an unknown preset"),
        ({"background": "stars"}, "an unknown background"),
        ({"font": "serif"}, "an unknown key"),
        ("ocean", "a section that is no map"),
      ]) {
        expect(
          () => TalkStyle.plain.merge(section, where: "p"),
          throwsA(isA<TalksFolderException>()),
          reason: "$section is $why",
        );
      }
    });

    test("writes the preset and background as Dart", () {
      const sky = TalkStyle(colors: "graphite", background: "sky");
      expect(
        sky.source,
        contains("const talkColors = SlideColors.graphite;"),
        reason: "the preset becomes a SlideColors constant",
      );
      expect(
        sky.source,
        contains("talkBackground = SlideBackground.sky;"),
        reason: "sky becomes SlideBackground.sky",
      );
      expect(
        TalkStyle.plain.source,
        contains("talkBackground = null;"),
        reason: "paper is no background at all",
      );
    });
  });

  test("the launcher gets Presentor's icon, not Flutter's", () {
    final files = managedRunnerFiles(withSpace: false);
    for (final MapEntry(key: path, value: stock) in runnerIcons.entries) {
      final icon = files["${FolderTemplate.launcherFolder}/$path"];
      expect(icon, isNotNull, reason: "Presentor manages $path");
      expect(
        hashOf(icon!),
        isNot(stock),
        reason: "$path is Presentor's icon, not the one flutter create makes",
      );
    }
  });

  test("the launcher may record a voice take with the microphone", () {
    const plist = "macos/Runner/Info.plist";
    expect(
      runnerFiles[plist],
      contains("<key>NSMicrophoneUsageDescription</key>"),
      reason: "macOS asks for the microphone with the reason the plist gives",
    );
    for (final entitlements in [
      "macos/Runner/DebugProfile.entitlements",
      "macos/Runner/Release.entitlements",
    ]) {
      expect(
        runnerFiles[entitlements],
        contains("<key>com.apple.security.device.audio-input</key>"),
        reason: "$entitlements lets a hardened app use the microphone",
      );
    }
    final root = Directory.systemTemp.createTempSync("stock_plist");
    addTearDown(() => root.deleteSync(recursive: true));
    final path = "${FolderTemplate.launcherFolder}/$plist";
    File("${root.path}/$path")
      ..createSync(recursive: true)
      ..writeAsStringSync(_stockInfoPlist);
    final change = planRunnerFiles(
      root.path,
      ManagedState(),
      withSpace: false,
    ).firstWhere((change) => change.path == path);
    expect(
      change.outcome,
      ManagedOutcome.replaced,
      reason: "the Info.plist flutter create makes is replaced on an upgrade",
    );
  });

  test("3D is switched on in every desktop runner, and not in a plain one", () {
    for (final (path, line) in const [
      (
        "linux/runner/my_application.cc",
        "fl_dart_project_set_enable_flutter_gpu(project, TRUE);",
      ),
      ("macos/Runner/Info.plist", "<key>FLTEnableFlutterGPU</key>"),
      ("windows/runner/main.cpp", "project.set_enable_flutter_gpu(true);"),
    ]) {
      final text = spaceRunnerFiles[path]!;
      expect(text, contains(line), reason: "$path lets the launcher draw 3D");
      expect(
        (text.isAsWritten(path), text.switchesOnGpu(path)),
        (true, true),
        reason: "$path is known again",
      );
      expect(
        plainRunners[path]!.switchesOnGpu(path),
        isFalse,
        reason: "$path of a plain launcher has no 3D",
      );
    }
    expect(
      hashOf(utf8.encode(plainLinuxRunner)),
      stockRunnerFiles[linuxRunner],
      reason: "the plain Linux runner is the one flutter create makes",
    );
  });

  test("runner files match the launcher of this repository", () {
    final launcher = Directory("../../apps/launcher");
    if (!launcher.existsSync()) {
      markTestSkipped("not inside the Presentor repository");
      return;
    }
    for (final MapEntry(key: path, value: text) in spaceRunnerFiles.entries) {
      final original = File("${launcher.path}/$path").readAsStringSync();
      final withoutNote = text
          .split("\n")
          .where((line) => !_isNote(line))
          .join("\n");
      expect(
        withoutNote,
        original,
        reason: "$path drifted from apps/launcher; copy it again",
      );
    }
  });
}

final _noteLines = RegExp(
  "^(// (Managed by Presentor|view can open|talks folder|draw in 3D)|<!-- Managed by Presentor)",
);

bool _isNote(String line) => _noteLines.hasMatch(line);

/// The macOS Info.plist `flutter create` makes.
const _stockInfoPlist = r"""
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>$(DEVELOPMENT_LANGUAGE)</string>
	<key>CFBundleExecutable</key>
	<string>$(EXECUTABLE_NAME)</string>
	<key>CFBundleIconFile</key>
	<string></string>
	<key>CFBundleIdentifier</key>
	<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>$(PRODUCT_NAME)</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$(FLUTTER_BUILD_NAME)</string>
	<key>CFBundleVersion</key>
	<string>$(FLUTTER_BUILD_NUMBER)</string>
	<key>LSMinimumSystemVersion</key>
	<string>$(MACOSX_DEPLOYMENT_TARGET)</string>
	<key>NSHumanReadableCopyright</key>
	<string>$(PRODUCT_COPYRIGHT)</string>
	<key>NSMainNibFile</key>
	<string>MainMenu</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
""";
