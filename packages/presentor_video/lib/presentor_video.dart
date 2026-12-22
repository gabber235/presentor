/// Video for Presentor slides.
///
/// A [VideoClip] names a video file or asset and holds the signals a
/// slide's script plays it with; a [VideoView] shows it on the slide. The
/// clip waits on its first frame until the script plays it, plays with
/// sound, can loop, and tells the script when it ended. Stills of a slide,
/// such as thumbnails and `presentor deck shoot`, show its poster instead,
/// so nothing headless needs the video plugin.
library;

import "package:presentor_video/src/video_clip.dart";
import "package:presentor_video/src/video_view.dart";

export "src/video_clip.dart";
export "src/video_view.dart";
