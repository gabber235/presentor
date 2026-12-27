import "dart:async";
import "dart:ui_web" as ui_web;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/browser.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/standalone/sound_bundle.dart";
import "package:presentor_launcher/src/studio/silent_sound.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/web_sound.dart";

/// The studio of each talk whose sound this page carries ([SoundBundle]), by
/// talk id, playing its layer in [built], once the page fetched what
/// describes that sound.
///
/// Gives none for a page without a bundle. A bundle that does not read is
/// logged and leaves the talks silent. A tab that shows the presenter view
/// offers the sound and plays none, since the slides in the other tab do.
Future<Map<String, TalkStudio>> bundledStudios(
  Map<String, StudioLayer> built, {
  String folder = SoundBundle.asset,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final description = "$folder/${SoundBundle.manifest}";
  final SoundBundle bundle;
  try {
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    if (!assets.listAssets().contains(description)) return const {};
    bundle = SoundBundle.parse(await rootBundle.loadString(description));
  } on Object catch (error) {
    debugPrint("sound: cannot read the sound of this page: $error");
    return const {};
  }
  final library = ValueNotifier(bundle.library);
  final files = {
    for (final file in bundle.files)
      "$folder/$file": ui_web.assetManager.getAssetUrl("$folder/$file"),
  };
  return {
    for (final id in bundle.talks)
      id: TalkStudio(
        ValueNotifier(built[id] ?? StudioLayer.none),
        library: library,
        openSound: browserTab?.isPresenter ?? false
            ? SilentSound.new
            : () => WebSound(SoundBundle.foldersOf(folder, id), files: files),
      ),
  };
}
