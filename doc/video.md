# Put video on a slide

In the talk package run `flutter pub add presentor_video`. This keeps the player plugin out of talks without video. Put the movie and poster in the talk's `assets` folder and list them under `flutter.assets` in its pubspec. Run `flutter pub get`. This example uses a talk named `relay`.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/presentor_video.dart";

final finish = VideoClip.asset(
  "assets/finish.mp4",
  package: "relay",
  name: "finish",
  length: 3.4.seconds,
  poster: const AssetImage("assets/finish.jpg", package: "relay"),
);

class Finish extends Slide {
  @override
  String get id => "finish";

  @override
  Widget build(BuildContext context) => VideoView(finish);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("still", (ref) sync* {});
    yield ref.stage("play", (ref) sync* {
      yield finish.play();
      yield finish.untilEnded(ref);
    });
  }
}
```

Set `length` to the measured duration. The clip keeps time from `play()` so a return or performance film can find the frame. Without a length, supply `atMost` to `untilEnded`. Use `syncTo` for a clip that follows a separate clock. `stop()` returns to the first frame. Avoid waiting for a looping clip to finish.

Stills show the poster. A player that fails to open lets the talk continue. `VideoView(finish, secret: true)` keeps a protected clip blurred and silent while locked. Use a sound lane for audio needed in a recorded mix.

## In a browser

Use `VideoClip.asset` and a format the target browser plays, such as H.264 in MP4 or WebM. A local file path cannot travel with a page. For `VideoClip.file` the browser shows the poster or a placeholder, logs the problem and marks the clip ended.

## Local files on desktop

For a file that stays on the presenting computer, use this declaration instead. Files outside the bundle show their poster in a performance film.

```dart
import "dart:io";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/presentor_video.dart";

VideoClip localFinish(Directory folder) => VideoClip.file(
  File.fromUri(folder.uri.resolve("finish.mp4")).path,
  name: "finish",
  length: 3.4.seconds,
  poster: FileImage(File.fromUri(folder.uri.resolve("finish.jpg"))),
);
```

Test both picture and sound on the presentation machine. macOS uses the system player, Windows uses Media Foundation and Linux uses GStreamer. On Linux run `presentor doctor` for development packages and check the playback plugins for your codecs. A missing runtime leaves the poster on screen and lets the script continue. On Windows N check the Media Feature Pack.
