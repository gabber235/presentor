# presentor_video

Play video with sound in a [Presentor](https://github.com/gabber235/presentor) talk. Add this package to the talk and list the movie under `flutter.assets`. Replace `relay` with your package name. Use an asset for browser builds. On Linux install GStreamer and playback codecs.

A `VideoClip` holds the playback state. A `VideoView` shows the first frame until the script starts it.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/presentor_video.dart";

final party = VideoClip.asset(
  "assets/party.mp4",
  package: "relay",
  name: "party",
  length: 3.4.seconds,
);

class Party extends Slide {
  @override
  String get id => "Party";

  @override
  Widget build(BuildContext context) => VideoView(party);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("still", (ref) sync* {});
    yield ref.stage("play", (ref) sync* {
      yield party.play();
      yield party.untilEnded(ref);
    });
  }
}
```

* Use the measured `length` so review and performance films can find the frame. Only assets supply film frames. Without a length, give `untilEnded` an `atMost`.
* `play()` starts from the beginning. `stop()` returns to the first frame. Set `volume` from 0 to 1. Avoid waiting for a looping clip to finish.
* A clip that cannot open within ten seconds falls back to its poster. A clip that does not loop also ends after five seconds without progress. The script can continue.
* Stills show the poster or a placeholder. Check live playback on the target machine.

See [video and posters](https://github.com/gabber235/presentor/blob/main/doc/video.md).
