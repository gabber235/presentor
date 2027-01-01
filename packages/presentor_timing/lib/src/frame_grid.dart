/// How many frames a talk plays a second.
///
/// Stage lengths, rests and presses are whole frames, counted from a start,
/// and become time only through [FrameCount.frames], so a play, a
/// presentation and a film press next on the same frame however many stages
/// came before.
const framesPerSecond = 60;

/// A number of frames of a talk, as time.
extension FrameCount on int {
  /// The moment this many frames after a start: the whole microsecond at or
  /// below it, where a presentation or a film at 60 frames a second ticks.
  Duration get frames => Duration(
    microseconds: this * Duration.microsecondsPerSecond ~/ framesPerSecond,
  );
}

/// A time on the frames of a talk.
extension FrameTime on Duration {
  /// The number of the frame nearest to this time after a start.
  int get inFrames =>
      (inMicroseconds * framesPerSecond / Duration.microsecondsPerSecond)
          .round();

  /// This time moved to the nearest frame.
  ///
  /// Seeking and playing on tick on whole frames, so at such a moment both
  /// show the same.
  Duration get onFrame => inFrames.frames;

  /// The first frame after this time.
  Duration get frameAfter =>
      ((inMicroseconds * framesPerSecond + framesPerSecond - 1) ~/
                  Duration.microsecondsPerSecond +
              1)
          .frames;
}
