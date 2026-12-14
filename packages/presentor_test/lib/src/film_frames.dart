import "package:presentor/presentor.dart";

/// How many frames of the talk ([Animator.framesPerSecond]) one frame of a
/// film at [fps] frames a second lasts.
///
/// Throws an [ArgumentError] for an [fps] that does not divide the talk's
/// frame rate, whose frames would fall between the frames a presentation
/// presses next on.
int talkFramesPerFilmFrame(int fps) {
  if (fps <= 0 || Animator.framesPerSecond % fps != 0) {
    throw ArgumentError.value(
      fps,
      "fps",
      "A film's frame rate divides the talk's "
          "${Animator.framesPerSecond} frames a second",
    );
  }
  return Animator.framesPerSecond ~/ fps;
}

/// The moment of frame [count] of a film at [fps] frames a second: a frame
/// of the talk, counted in whole frames so a long film never drifts.
///
/// Throws what [talkFramesPerFilmFrame] throws.
Duration filmFrameTime(int count, int fps) =>
    Animator.timeOf(count * talkFramesPerFilmFrame(fps));

/// The moment of every frame of a film at [fps] frames a second, from the
/// start through [until] ([filmFrameTime]).
///
/// Throws what [talkFramesPerFilmFrame] throws.
List<Duration> filmFramesUntil(Duration until, int fps) {
  final every = talkFramesPerFilmFrame(fps);
  return [
    for (var count = 0; Animator.timeOf(count * every) <= until; count++)
      Animator.timeOf(count * every),
  ];
}
