import "dart:io";

import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/standalone/sound_bundle.dart";
import "package:presentor_launcher/src/standalone/sound_bundle_io.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_session_io.dart";

/// The studio of each talk whose sound this app carries ([SoundBundle]), by
/// talk id, playing its layer in [built]: the audio of its own assets
/// through the player the launcher uses, with no session to write one.
///
/// Gives none for an app without a bundle, such as one `presentor run`
/// opened, and on a platform whose assets are no files. A bundle that does
/// not read is logged and leaves the talks silent; a file missing from it is
/// logged and silences only its own clips.
///
/// The bundle is read from [folder], or from the assets of the running app.
Future<Map<String, TalkStudio>> bundledStudios(
  Map<String, StudioLayer> built, {
  String? folder,
}) async {
  final assets = folder ?? _bundleFolder();
  if (assets == null) return const {};
  final SoundBundle? bundle;
  try {
    bundle = Directory(assets).readSoundBundle();
  } on Object catch (error) {
    debugPrint("sound: cannot read the sound of this app: $error");
    return const {};
  }
  if (bundle == null) return const {};
  for (final file in Directory(assets).missingOf(bundle)) {
    debugPrint("sound: this app lacks $file");
  }
  final library = ValueNotifier(bundle.library);
  return {
    for (final id in bundle.talks)
      id: TalkStudio(
        ValueNotifier(built[id] ?? StudioLayer.none),
        library: library,
        openSound: liveSoundOf(SoundBundle.foldersOf(assets, id)),
      ),
  };
}

String? _bundleFolder() {
  final program = p.dirname(Platform.resolvedExecutable);
  final assets = switch (defaultTargetPlatform) {
    TargetPlatform.macOS => p.join(
      p.dirname(program),
      "Frameworks",
      "App.framework",
      "Resources",
      "flutter_assets",
    ),
    TargetPlatform.linux ||
    TargetPlatform.windows => p.join(program, "data", "flutter_assets"),
    _ => null,
  };
  return assets == null ? null : p.join(assets, SoundBundle.asset);
}
