/// What `presentor build` runs, headless on the presenter's machine, to
/// gather the sound a built app plays. An app never imports this.
library;

export "src/standalone/gather_sound.dart";
export "src/standalone/sound_bundle.dart" show SoundBundle;
export "src/standalone/sound_bundle_io.dart" show SoundBundleFolder;
