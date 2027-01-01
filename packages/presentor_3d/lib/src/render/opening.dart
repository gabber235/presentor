import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";

/// What a space shows until it can show itself, when it opens with depth: the
/// picture of that moment from an earlier time, when there is one that is still
/// true.
class Opening {
  /// Looks in [_pictures] for the picture of [look]. Where that takes a while,
  /// it tells [_changed] once it knows.
  Opening(this._pictures, this.look, this._changed) {
    switch (look == null ? null : _pictures.find(look!)) {
      case final Future<ui.Image?> found:
        unawaited(
          found.then((picture) {
            if (_isOver) return picture?.dispose();
            _take(picture);
            _changed();
          }),
        );
      case final ui.Image? picture:
        _take(picture);
    }
  }

  final FirstPictures _pictures;
  final VoidCallback _changed;

  /// What the space shows first, or null for a moment that does not come back.
  final FirstLook? look;

  ui.Image? _picture;
  bool _isOver = false;
  bool _hasNone = false;

  void _take(ui.Image? picture) {
    _picture = picture;
    _hasNone = picture == null;
  }

  /// Draws the picture over [box], and says whether there was one.
  bool paint(Canvas canvas, Rect box) {
    final picture = _picture;
    if (picture == null) return false;
    canvas.drawImageRect(
      picture,
      Offset.zero & Size(picture.width.toDouble(), picture.height.toDouble()),
      box,
      Paint()..filterQuality = FilterQuality.medium,
    );
    return true;
  }

  /// The space shows itself from now on. What [draw] draws on a canvas of
  /// [size] is kept for the next time when there was no picture, with [ratio]
  /// dots per pixel.
  void end(Size size, double ratio, void Function(Canvas canvas) draw) {
    final look = this.look;
    if (_hasNone && look != null) {
      final recorder = ui.PictureRecorder();
      draw(Canvas(recorder)..scale(ratio));
      final drawn = recorder.endRecording();
      unawaited(
        drawn
            .toImage(
              max(1, (size.width * ratio).round()),
              max(1, (size.height * ratio).round()),
            )
            .then((image) => _pictures.keep(look, image))
            .whenComplete(drawn.dispose),
      );
    }
    dispose();
  }

  /// Lets go of the picture.
  void dispose() {
    _isOver = true;
    _picture?.dispose();
    _picture = null;
  }
}

/// The colour a space has before anything of it is there.
extension DarkGround on Light {
  /// That of the ground in this light: dark by night and never white.
  Color get onGround {
    final strength = pow(power.clamp(0, 1), 1 / 2.2).toDouble();
    final ground = sky.ground;
    return Color.from(
      alpha: 1,
      red: ground.r * strength,
      green: ground.g * strength,
      blue: ground.b * strength,
    );
  }
}
