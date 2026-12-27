# Share a desktop app

Build on the target system. From a talks folder, run `presentor build relay` for this computer. The explicit platforms are `macos`, `windows` and `linux`. For a browser see [web publishing](web.md).

Copy the **whole** output under `build/apps/relay/<platform>`. It opens straight into the talk. Test on the destination machine with the network disconnected. The recipient needs neither Flutter nor the talks folder. Studio only opens in the development launcher.

## What travels with it

The app includes the selected talk, its dependencies, all its declared assets and the Studio settings. Those can contain clip names, credits and sources even for muted clips. Speaker notes, answers and private material can be in the program. A cover prevents accidental display. It cannot remove the underlying files. For a public build use a copy with private material removed.

Live audio includes clips on reachable stages, beats and marks, library picks and sound beds. The build prepares stretched and pitched versions. Fixed film times, unused library files, the Studio database and rehearsal logs stay behind.

The build discovers effects during a play through. For a sound played only from a live action, have an extension return it from `PresentationExtension.liveEffects` or list it under the talk's existing `presentor` section.

```yaml
presentor:
  deck: relayDeck
  sounds: [cheer, buzzer]
```

A missing or mismatched audio file can stop a build. For Git LFS pointers run `git lfs pull`. Check warnings about missing pins and unresolved merges.

## Sound check

Press **A** to enable sound. Check effects, music and voice with **E**, **U** and **V**. The app remembers the mix on this computer. Play the loudest and quietest passages through the actual speakers.

Use [bundled video](video.md). A local file path points to the original computer. On Linux verify GStreamer and playback codecs or the audience may see only the poster.
