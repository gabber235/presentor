# presentor_video

Video on [Presentor](https://github.com/gabber235/presentor) slides: a `.mov` or `.mp4` on disk or an asset (on macOS also HEVC, such as the clip of an iPhone Live Photo), with sound. It plays through the [`video_player`](https://pub.dev/packages/video_player) plugin, which is why it is a package of its own: the `presentor` package stays free of plugins.

A `VideoClip` names the video and holds the signals a slide's script plays it with; a `VideoView` shows it. The clip waits frozen on its first frame until the script plays it:

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/presentor_video.dart";

final party = VideoClip.asset("assets/party.mp4", name: "party", length: 3.4.seconds);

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

- Give the clip its `length` and it keeps its own time from `play()` on. The film of a recorded show then finds the right frame, coming back to the slide goes on where the clip would be, and `untilEnded` knows how long to wait. Only an asset shows its frames in a film. Without a length, give `untilEnded` an `atMost`.
- `play()` plays the clip from its first frame and `stop()` freezes it there again.
- `loop: true` starts it over at its end; `volume` runs from 0 to 1.
- A clip that does not loop sets its `ended` signal at its end, or at once when it cannot play; `untilEnded(ref, atMost: ...)` waits for it.
- A video that does not open within 10 seconds, or stands still for 5 while it plays, counts as one that cannot play: it shows its poster, or a stand-in, and the script goes on. A clip that loops is not watched for standing still.
- Stopping a clip, or leaving its slide, also takes back a play that is still being asked for, so nothing sounds late.
- Only the live presentation opens the video. Stills of a slide (thumbnails, the presenter view, golden tests, `presentor deck shoot`) show the clip's `poster`, or a plain stand-in, so nothing headless needs the plugin. There, and in the play through of the deck that jumps land on, the clip never ends by itself, so a wait for its end lasts its whole `atMost`.

See [video and posters](https://github.com/gabber235/presentor/blob/main/doc/video.md).
