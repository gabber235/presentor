import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/frame/frame_walk.dart";
import "package:presentor_test/src/frame/shape.dart";
import "package:presentor_test/src/take.dart";

export "package:presentor_test/src/frame/shape.dart";

/// What is visible on the canvas of a take.
extension TakeFrames on Take {
  /// Everything visible on the canvas at the moment shown now.
  ///
  /// Walks what the slide laid out: text, filled and bordered boxes,
  /// pictures and [Inspect] regions, and replays every [CustomPainter] on a
  /// canvas that records what it draws. Content that is fully transparent,
  /// offstage or clipped away is left out.
  Frame frame() {
    final root = canvas;
    final walk = FrameWalk(root)
      ..visit(
        root,
        opacity: 1,
        clip: Offset.zero & root.size,
        regions: const [],
        page: null,
      );
    return Frame(
      canvas: root.size,
      shapes: walk.shapes,
      background: walk.background,
    );
  }
}

/// Where the letters of a [LetterText] stand in a take.
extension TakeLetters on Take {
  /// Where the first letter of the [LetterText] whose properties are
  /// labelled [label] stands now: the top left of its first piece.
  Offset firstLetter(String label) =>
      frame().textWithin(label).first.bounds.topLeft;

  /// Where the first letter of [label] stands at [typing], while the text
  /// is typed, and at [typed], once it is typed out, in [stage]: the two
  /// are the same when the text is typed where it ends.
  Future<({Offset typing, Offset typed})> firstLetterWhileTyped(
    String label, {
    required int stage,
    required Duration typing,
    required Duration typed,
  }) async {
    await seek(stage: stage, time: typing);
    final during = firstLetter(label);
    await seek(stage: stage, time: typed);
    return (typing: during, typed: firstLetter(label));
  }
}
