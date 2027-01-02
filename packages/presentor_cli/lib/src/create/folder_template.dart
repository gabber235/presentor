import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create/runner_files.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";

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
    String? talkFolder,
  }) : talkFolder = talkFolder ?? "talks/$talk" {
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

  /// The Flutter releases this version of Presentor was checked with. A newer
  /// one may change how windows open, which Presentor reaches into Flutter
  /// for. pub ignores such a limit in a package a talk depends on, so `presentor check`
  /// tells it.
  static const checkedFlutter = ">=3.50.0 <3.51.0";

  /// Whether [name] is a valid Dart package name.
  static bool isPackageName(String name) =>
      RegExp(r"^[a-z][a-z0-9_]*$").hasMatch(name) && !_reserved.contains(name);

  static final _taken = {
    rootPackage,
    launcherFolder,
    "flutter",
    "flutter_test",
    ...FrameworkSource.allPackages.keys,
  };

  static const _reserved = {
    "abstract", "as", "assert", "async", "await", "break", "case", "catch", //
    "class", "const", "continue", "default", "do", "dynamic", "else", "enum",
    "export", "extends", "external", "false", "final", "finally", "for",
    "if", "implements", "import", "in", "is", "library", "new", "null",
    "operator", "part", "rethrow", "return", "static", "super", "switch",
    "this", "throw", "true", "try", "typedef", "var", "void", "while", "with",
  };

  /// The folder of the talk below the root, with `/` between its parts.
  final String talkFolder;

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
  String get title => talk.inWords;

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
    "$launcherFolder/lib/main.dart": launcherMain(launcherFolder),
    for (final MapEntry(:key, :value) in runnerFiles.entries)
      "$launcherFolder/$key": value,
    ...talkFiles,
  };

  /// The files of the talk alone, by their path in the folder.
  Map<String, String> get talkFiles => {
    "$talkFolder/pubspec.yaml": _talkPubspec,
    "$talkFolder/analysis_options.yaml":
        "include: ${p.posix.relative("analysis_options.yaml", from: talkFolder)}\n",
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
| List the talks, or the slides of one | `presentor list [talk] [where]` |
| Present a talk | `presentor run $talk` |
| Pick a talk from a list | `presentor run` |
| Start another talk | `presentor add <name>` |
| Check the folder and its talks after a change | `presentor check [talk] [where]` |
| Look at slides as pictures or a film | `presentor shoot <talk> [where]`, `presentor film <talk> [where]` |
| Build an app for one talk | `presentor build $talk [platform]` |
| Check the code | `flutter analyze` and `flutter test` in a talk |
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

`presentor add <name>` makes `talks/<name>` with a few first slides and puts
it in the launcher. Then `presentor run <name>` opens it.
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

Once a talk draws in 3D (`presentor_3d`), `presentor upgrade` also switches on
Flutter GPU in the runner of every desktop, and adds
`linux/runner/amd_lost_depth.h`, which keeps blocks of the picture from falling
away on an AMD card. When no talk does any more, it takes them out again.
""";

  /// The `lib/main.dart` of the launcher package called [launcher].
  static String launcherMain(String launcher) =>
      """
import "package:$launcher/talks.g.dart";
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

/// How long the talk may take, which one slide shows and the presenter view
/// (P) counts against. The plans of the slides add up to it.
final _goal = 5.minutes;

/// The slides of $title, in the order they are shown.
final $deck = Deck(
  title: "$title",
  colors: talkColors,
  background: talkBackground,
  plannedDuration: _goal,
  slides: [const _Opening(), _Steps(), _Goal(), _Closing()],
);

/// The opening slide, with what the presenter says and how long it takes.
class _Opening extends SplashScreenSlide {
  const _Opening()
    : super(id: "title", title: "$title", subtitle: "A first talk");

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    ref.say("Welcome. Say in one sentence what people take home.");
    ref.plan(45.seconds);
    yield* super.script(ref);
  }
}

/// Three cards in a row. Each press of next brings the one it talks about.
class _Steps extends Slide {
  _Steps();

  static const _steps = [
    ("write", "Write", "Every slide is code, so your agent can write it too."),
    ("rehearse", "Rehearse", "Practise with the presenter view, P."),
    ("present", "Present", "Next goes on and back goes back. Try both here."),
  ];

  @override
  String get id => "steps";

  @override
  String get heading => "Three steps";

  @override
  String get label => heading;

  late final _cards = [
    for (final (name, _, _) in _steps)
      TransitionProperties.hidden(debugLabel: name),
  ];

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final (index, (name, _, note)) in _steps.indexed) {
      yield ref.stage(name, (ref) sync* {
        ref.say(note);
        ref.plan(1.minutes);
        final card = _cards[index].enter(Entrance.pop);
        yield index == 0 ? runningHeading.play(card) : card;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return SlideFrame.titled(
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.spacing.xl,
          children: [
            for (final (index, (_, step, _)) in _steps.indexed)
              Transition(
                properties: _cards[index],
                child: SlideCard(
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
              ),
          ],
        ),
      ),
    );
  }
}

/// The time the talk is planned for, large.
class _Goal extends ContentSlide {
  _Goal() : super(id: "goal", title: "Fit the time", body: const _Minutes());

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    ref.say("Rehearse until the talk fits this time.");
    ref.plan(45.seconds);
    yield* super.script(ref);
  }
}

class _Minutes extends StatelessWidget {
  const _Minutes();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Text(
      "\${_goal.inMinutes} min",
      style: tokens.numbers.copyWith(fontSize: 240, color: tokens.accent),
    );
  }
}

/// The last slide.
class _Closing extends ClosingSlide {
  _Closing() : super(id: "end", title: "Thank you", subtitle: "Questions?");

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    ref.say("Thank everyone and take the first question.");
    ref.plan(30.seconds);
    yield* super.script(ref);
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
