import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create/runner_files.dart";
import "package:presentor_cli/src/talk_style.dart";

/// What `presentor create` makes: a talks folder with a launcher and one
/// starter talk, as files by their path in the folder.
///
/// The launcher's platform folders come from `flutter create`; [files]
/// holds what is written over and next to them.
class FolderTemplate {
  /// A folder whose first talk is [talk], in the colour preset [colors] on
  /// [background], depending on the Presentor packages from [framework].
  FolderTemplate({
    required this.talk,
    required this.framework,
    this.colors = "sky",
    this.background = "sky",
  }) {
    if (!isPackageName(talk) || _taken.contains(talk)) {
      throw ArgumentError.value(
        talk,
        "talk",
        "must be a Dart package name in lower case with underscores, and "
            "not one of ${_taken.join(", ")}",
      );
    }
    if (!TalkStyle.presets.contains(colors)) {
      throw ArgumentError.value(
        colors,
        "colors",
        "must be one of ${TalkStyle.presets.join(", ")}",
      );
    }
    if (!TalkStyle.backgrounds.contains(background)) {
      throw ArgumentError.value(
        background,
        "background",
        "must be one of ${TalkStyle.backgrounds.join(", ")}",
      );
    }
  }

  /// The package name of the first talk, such as `my_talk`.
  final String talk;

  /// The colour preset of the folder, one of [TalkStyle.presets].
  final String colors;

  /// The page background of the folder, one of [TalkStyle.backgrounds].
  final String background;

  /// Where the Presentor packages come from.
  final FrameworkSource framework;

  /// The name of the root package of the workspace.
  static const rootPackage = "talks_folder";

  /// The folder of the launcher app.
  static const launcherFolder = "launcher";

  /// The lowest Flutter version the folder runs on.
  static const flutterVersion = ">=3.50.0";

  /// Whether [name] is a valid Dart package name.
  static bool isPackageName(String name) =>
      RegExp(r"^[a-z][a-z0-9_]*$").hasMatch(name) && !_reserved.contains(name);

  static final _taken = {
    rootPackage,
    launcherFolder,
    "flutter",
    "flutter_test",
    ...FrameworkSource.packages.keys,
  };

  static const _reserved = {
    "abstract", "as", "assert", "async", "await", "break", "case", "catch", //
    "class", "const", "continue", "default", "do", "dynamic", "else", "enum",
    "export", "extends", "external", "false", "final", "finally", "for",
    "if", "implements", "import", "in", "is", "library", "new", "null",
    "operator", "part", "rethrow", "return", "static", "super", "switch",
    "this", "throw", "true", "try", "typedef", "var", "void", "while", "with",
  };

  /// The folder of the first talk.
  String get talkFolder => "talks/$talk";

  /// The name of the talk's top level deck, such as `myTalkDeck`.
  String get deck {
    final words = talk.split("_").where((word) => word.isNotEmpty).toList();
    return [
      words.first,
      for (final word in words.skip(1))
        word[0].toUpperCase() + word.substring(1),
      "Deck",
    ].join();
  }

  /// The talk's title as people read it, such as `My Talk`.
  String get title => talk
      .split("_")
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(" ");

  /// Every file the folder gets besides what `flutter create` makes, by its
  /// path in the folder.
  Map<String, String> get files => {
    "pubspec.yaml": _rootPubspec,
    "analysis_options.yaml": _analysisOptions,
    ".gitignore": _gitignore,
    "README.md": _readme,
    "$launcherFolder/pubspec.yaml": _launcherPubspec,
    "$launcherFolder/analysis_options.yaml": _launcherAnalysisOptions,
    "$launcherFolder/README.md": _launcherReadme,
    "$launcherFolder/lib/main.dart": _launcherMain,
    for (final MapEntry(:key, :value) in runnerFiles.entries)
      "$launcherFolder/$key": value,
    "$talkFolder/pubspec.yaml": _talkPubspec,
    "$talkFolder/analysis_options.yaml":
        "include: ../../analysis_options.yaml\n",
    "$talkFolder/lib/$talk.dart": _talkLibrary,
    "$talkFolder/test/flutter_test_config.dart": _talkTestConfig,
    "$talkFolder/test/${talk}_test.dart": _talkTest,
  };

  /// What `flutter create` makes in the launcher that the folder does not
  /// keep, by its path in the folder.
  static const dropped = ["$launcherFolder/test"];

  String get _environment =>
      """
environment:
  sdk: ^3.10.0
  flutter: "$flutterVersion"
""";

  String get _rootPubspec =>
      """
# A Presentor talks folder: one launcher app and the talks it runs. Every
# package listed under workspace shares one dependency resolution.
name: $rootPackage
publish_to: "none"

$_environment
workspace:
  - $launcherFolder
  - $talkFolder

${framework.overrides}presentor:
  # The look every talk inherits; a talk may set its own under
  # presentor: style: in its pubspec. Colors: ${TalkStyle.presets.join(", ")};
  # background: ${TalkStyle.backgrounds.join(", ")}.
  style:
    colors: $colors
    background: $background
""";

  static const _analysisOptions = """
include: package:flutter_lints/flutter.yaml

linter:
  rules:
    prefer_double_quotes: true
    require_trailing_commas: true

analyzer:
  exclude:
    - build/**
""";

  static const _gitignore = """
.dart_tool/
build/
.flutter-plugins-dependencies
*.iml
.idea/
.DS_Store
""";

  String get _readme =>
      """
# Talks

Presentations made with [Presentor](https://pub.dev/packages/presentor):
every slide is Flutter code. Each talk is a package under `talks/`; the app
in `$launcherFolder/` runs them all.

| To | Run |
| --- | --- |
| List the talks | `presentor talks` |
| Present a talk | `presentor run $talk` |
| Pick a talk from a list | `presentor run` |
| Render or check slides headless | `presentor deck help` |
| Build an app for one talk | `presentor build $talk [platform]` |
| Check the code | `flutter analyze` and `flutter test` in a talk |
| Check the folder | `presentor doctor` |
| Update Presentor | `presentor upgrade` (`--check` only looks) |

Coding agents find how to work here in `AGENTS.md`, and the Presentor
skills in their own folder (such as `.claude/skills/`). `presentor upgrade`
keeps both current.

## Style

The look of every talk comes from the root `pubspec.yaml`:

```yaml
presentor:
  style:
    colors: $colors
    background: $background
```

`colors` is one of ${TalkStyle.presets.map((preset) => "`$preset`").join(", ")};
`background` is `sky` (a soft gradient behind every slide) or `paper` (plain).
A talk may set its own under the same keys in its `pubspec.yaml`.
`presentor generate`, which `run`, `build` and `deck` also do, writes
`lib/${TalkStyle.file.split("/").last}` in each talk; its deck reads
`talkColors` and `talkBackground` from there.

## Adding a talk

1. Copy `$talkFolder` to `talks/<name>`, set `name: <name>` in its
   `pubspec.yaml` and rename `lib/$talk.dart` to `lib/<name>.dart`.
2. Add `talks/<name>` to the `workspace` list of the root `pubspec.yaml`.
3. Rename the deck and name it under `presentor: deck:` in the talk's
   `pubspec.yaml`.
4. Run `flutter pub get` and `presentor generate`.
""";

  String get _launcherPubspec =>
      """
name: $launcherFolder
description: "Runs every talk of this folder from one app."
publish_to: "none"
version: 1.0.0+1

$_environment
resolution: workspace

dependencies:
  flutter:
    sdk: flutter
  $talk:
    path: ../$talkFolder
${framework.dependency("presentor")}${framework.dependency("presentor_launcher")}
dev_dependencies:
  flutter_lints: ^6.0.0
  flutter_test:
    sdk: flutter
${framework.dependency("presentor_test")}
flutter:
  uses-material-design: true

presentor:
  launcher: true
""";

  static const _launcherAnalysisOptions = """
include: ../analysis_options.yaml

analyzer:
  exclude:
    - build/**
    - linux/**
    - macos/**
    - web/**
    - windows/**
""";

  static const _launcherReadme = """
# Launcher

Runs every talk of this folder from one app. `lib/talks.g.dart` is written
by `presentor generate`; `lib/main.dart` hands it to `runLauncher`.

The platform folders are what `flutter create` makes, with these files
written over by `presentor create` so the presenter view opens in a window
of its own. Each says so at its top; keep them when you update the runner.

- `macos/Runner/AppDelegate.swift` starts the engine without a window.
- `macos/Runner/Base.lproj/MainMenu.xib` has no window.
- `macos/Runner/DebugProfile.entitlements` and `Release.entitlements` turn
  the sandbox off, so rehearsals can be recorded, and allow downloads for
  handouts.
- `windows/runner/main.cpp` starts the engine without a window.

Linux needs no change.
""";

  static const _launcherMain =
      """
import "package:$launcherFolder/talks.g.dart";
import "package:presentor_launcher/presentor_launcher.dart";

void main() => runLauncher(talks);
""";

  String get _talkPubspec =>
      """
name: $talk
description: "A Presentor talk."
publish_to: "none"
version: 0.1.0

$_environment
resolution: workspace

dependencies:
  flutter:
    sdk: flutter
${framework.dependency("presentor")}
dev_dependencies:
  flutter_lints: ^6.0.0
  flutter_test:
    sdk: flutter
${framework.dependency("presentor_test")}
flutter:
  uses-material-design: true

presentor:
  deck: $deck
  # Set style: here to differ from the folder, such as
  # style:
  #   colors: ember
  #   background: paper
""";

  String get _talkLibrary =>
      """
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:$talk/style.g.dart";

/// The slides of $title, in the order they are shown.
final $deck = Deck(
  title: "$title",
  colors: talkColors,
  background: talkBackground,
  slides: [
    const SplashScreenSlide(
      id: "title",
      title: "$title",
      subtitle: "A first talk",
    ),
    SectionSlide(id: "start", title: "Getting started"),
    ContentSlide(id: "steps", title: "Three steps", body: const _Steps()),
    ContentSlide(
      id: "count",
      title: "Slides in this talk",
      body: const _Count(),
    ),
    ClosingSlide(id: "end", title: "Thank you", subtitle: "Questions?"),
  ],
);

/// Three cards in a row, each with its own tile mark.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: tokens.spacing.xl,
      children: [
        for (final step in ["Write", "Rehearse", "Present"])
          SlideCard(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: tokens.spacing.lg,
              children: [
                TileMark(step, size: 160),
                Text(step, style: tokens.title),
              ],
            ),
          ),
      ],
    );
  }
}

/// One large figure in the numbers style.
class _Count extends StatelessWidget {
  const _Count();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Text(
      "5",
      style: tokens.numbers.copyWith(fontSize: 240, color: tokens.accent),
    );
  }
}
""";

  static const _talkTestConfig = """
import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadAppFonts();
  await testMain();
}
""";

  String get _talkTest =>
      """
import "package:$talk/$talk.dart";
import "package:presentor_test/presentor_test.dart";

void main() => $deck.testLintAtRest();
""";
}
