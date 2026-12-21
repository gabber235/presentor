# presentor_video

Video on [Presentor](https://github.com/gabber235/presentor) slides: a `.mov` or `.mp4` on disk or an asset (on macOS also HEVC, such as the clip of an iPhone Live Photo), with sound. It plays through the [`video_player`](https://pub.dev/packages/video_player) plugin, which is why it is a package of its own: the `presentor` package stays free of plugins.

A `VideoClip` names the video and holds the signals a slide's script plays it with; a `VideoView` shows it. The clip waits frozen on its first frame until the script plays it:

```dart
final party = VideoClip.file("/Users/presenter/Movies/party.mov", name: "party");

class Party extends Slide {
  @override
  String get id => "Party";

  @override
  Widget build(BuildContext context) => VideoView(party);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("still", (ref) sync* {});
    yield* ref.stage("play", (ref) sync* {
      yield* ref(party.play());
      yield* party.untilEnded(ref, atMost: 4.seconds);
    });
  }
}
```

- `play()` plays the clip from its first frame and `stop()` freezes it there again.
- `loop: true` starts it over at its end; `volume` runs from 0 to 1.
- A clip that does not loop sets its `ended` signal at its end, or at once when it cannot play; `untilEnded(ref, atMost: ...)` waits for it.
- Only the live presentation opens the video. Stills of a slide (thumbnails, the presenter view, golden tests, `presentor deck shoot`) show the clip's `poster`, or a plain stand-in, so nothing headless needs the plugin. There, and in the play through of the deck that jumps land on, the clip never ends by itself, so a wait for its end lasts its whole `atMost`.

See "Video" in the [guide](https://github.com/gabber235/presentor/blob/main/doc/guide.md).
