# Starter sounds

The sounds `presentor sounds starter` copies into a talks folder's sound
library, grouped by kind in a folder each. Every one is from an audio pack
of Kenney (https://kenney.nl/assets/category:Audio), whose page and
`License.txt` say it is Creative Commons Zero (CC0 1.0), converted from OGG
to 16 bit mono WAV at 48 kHz. `sounds.json` names the kind, the pack page,
the license and the author of each file.

Kenney has no whoosh: the whoosh group holds the closest it has, the sweeps
of its interface sounds (`maximize` and `minimize`).

After changing a sound or `sounds.json`, run `dart run tool/bundle.dart` in
`packages/presentor_cli`, which carries them in `lib/src/sounds/starter.g.dart`.
