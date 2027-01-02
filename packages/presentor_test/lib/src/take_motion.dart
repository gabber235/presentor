import "dart:math";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/motion/light_grid.dart";
import "package:presentor_test/src/motion/motion_finding.dart";
import "package:presentor_test/src/motion/motion_watch.dart";
import "package:presentor_test/src/take.dart";

/// One thing that is wrong with how a slide moves, and when.
class SlideMotionFinding {
  /// Places [finding] on the slide with the index [slide] and the id
  /// [slideId], from the moment [from] to the moment [to].
  const SlideMotionFinding(
    this.finding, {
    required this.slide,
    required this.slideId,
    required this.from,
    required this.to,
  });

  /// What is wrong.
  final MotionFinding finding;

  /// The index of the slide in its deck, counting from 0.
  final int slide;

  /// The id of the slide.
  final String slideId;

  /// The moment of the first frame that shows it.
  final Moment from;

  /// The moment of the last frame that shows it.
  final Moment to;

  /// The finding with the slide and the stage counting from 1.
  Map<String, Object?> toJson() => {
    "rule": finding.rule.name,
    "level": finding.level.name,
    "message": finding.message,
    "slide": slide + 1,
    "id": slideId,
    ...from.toJson(),
    "untilMs": to.time.inMilliseconds,
  };

  /// Such as `problem flicker at slide 7 (TcpSlide) stage 2 +1.20s to 2.50s:
  /// the light goes up and down with every frame`.
  @override
  String toString() {
    final until = to == from ? "" : " to ${to.seconds}";
    return "${finding.level.name} ${finding.rule.name} at slide ${slide + 1} "
        "($slideId) $from$until: ${finding.message}";
  }
}

/// Judges how a slide moves that was drawn before.
extension DeckMotion on Deck {
  /// What is wrong with the motion of [stage] of the slide with the index
  /// [slide], of which [light] is every frame from its first one on
  /// ([TakeMotion.lightAt]). With [keepsMoving] it should never rest.
  List<SlideMotionFinding> judgeMotion(
    Iterable<LightGrid> light,
    int slide,
    int stage, {
    bool keepsMoving = false,
  }) {
    final watch = MotionWatch(fps: framesPerSecond, keepsMoving: keepsMoving);
    light.forEach(watch.add);
    return [
      for (final finding in watch.finish())
        SlideMotionFinding(
          finding,
          slide: slide,
          slideId: slides[slide].id,
          from: Moment(stage, finding.first.frames),
          to: Moment(stage, finding.last.frames),
        ),
    ];
  }
}

/// Checks how a slide moves.
extension TakeMotion on Take {
  /// How wide the pictures are that the check looks at: wide enough for a mean
  /// of every cell, and quick to draw.
  static const _width = 320;

  /// What is wrong with the motion of the slide in every stage, or in
  /// [stages]: light that flickers, jumps, a picture that stands still where it
  /// should move and uneven motion ([MotionWatch]).
  ///
  /// Draws every frame of a stage, sixty a second, until [after] past its end,
  /// so it takes longer than a look at the slide at rest. The take has to be
  /// one for a film ([DrawnFor.film]). Stages are judged one by one: what
  /// changes as the next one starts is no jump. With [keepsMoving] the stages
  /// should never rest, as in a film, so it is told when they do.
  ///
  /// [onFrame] is called for every frame with its light.
  ///
  /// Leaves the take at the end of the last stage it looked at.
  Future<List<SlideMotionFinding>> motion({
    Iterable<int>? stages,
    Duration after = const Duration(seconds: 1),
    bool keepsMoving = false,
    void Function(LightGrid light)? onFrame,
  }) async {
    if (use != DrawnFor.film) {
      throw StateError("Only a take for a film has every frame to judge");
    }
    final findings = <SlideMotionFinding>[];
    for (final (stage, step) in script.indexed) {
      if (stages != null && !stages.contains(stage)) continue;
      final light = <LightGrid>[];
      final end = step.duration + after;
      while (light.length.frames <= end) {
        light.add(await lightAt(Moment(stage, light.length.frames)));
        onFrame?.call(light.last);
      }
      findings.addAll(
        await confirmed(
          deck.judgeMotion(light, slide, stage, keepsMoving: keepsMoving),
          keepsMoving: keepsMoving,
        ),
      );
    }
    return findings;
  }

  /// [findings] without the jumps that are not there at full size.
  ///
  /// The small pictures of [lightAt] make a letter that moves by one of their
  /// dots jump by several of a real screen. Only jumps are looked at again:
  /// light that flickers in fine grains is lost in the means of a large picture.
  Future<List<SlideMotionFinding>> confirmed(
    List<SlideMotionFinding> findings, {
    bool keepsMoving = false,
  }) async {
    final sure = <SlideMotionFinding>[];
    for (final found in findings) {
      if (found.finding.rule != MotionRule.jump) {
        sure.add(found);
        continue;
      }
      final stage = found.from.stage;
      final start = max(0, found.from.time.inFrames - _around);
      final end = found.to.time.inFrames + _around;
      final watch = MotionWatch(fps: framesPerSecond, keepsMoving: keepsMoving);
      for (var frame = start; frame <= end; frame++) {
        watch.add(
          await lightAt(
            Moment(stage, frame.frames),
            width: deck.canvasSize.width.round(),
          ),
        );
      }
      final isThere = watch.finish().any(
        (it) =>
            it.rule == found.finding.rule &&
            start + it.first <= found.to.time.inFrames + 1 &&
            start + it.last >= found.from.time.inFrames - 1,
      );
      if (isThere) sure.add(found);
    }
    return sure;
  }

  /// How many frames before and after a finding are drawn again with it.
  static const _around = framesPerSecond ~/ 2;

  /// How light the slide is at [moment], as [motion] looks at it: in a picture
  /// that is [width] wide.
  Future<LightGrid> lightAt(Moment moment, {int width = _width}) async {
    await seek(stage: moment.stage, time: moment.time);
    final picture = await image(scale: width / deck.canvasSize.width);
    try {
      final data = await TestWidgetsFlutterBinding.instance.runAsync(
        () => picture.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      return LightGrid.ofRgba(
        data!.buffer.asUint8List(),
        width: picture.width,
        height: picture.height,
      );
    } finally {
      picture.dispose();
    }
  }
}
