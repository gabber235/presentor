/// The launcher app of a Presentor talks folder: a picker with every talk,
/// the presenter stage and handout export.
///
/// A folder's app is one call:
///
/// ```dart
/// import "package:presentor_launcher/presentor_launcher.dart";
///
/// import "talks.g.dart";
///
/// void main() => runLauncher(talks);
/// ```
library;

export "src/launcher_app.dart" show LauncherApp, TalkApp;
export "src/run_launcher.dart";
export "src/studio/studio_session.dart" show TalkStudio;
export "src/studio_live.dart";
