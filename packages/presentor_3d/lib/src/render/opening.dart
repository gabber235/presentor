import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/solid.dart";

/// What is known of the page of a solid before it is drawn.
extension PlainPage on Solid {
  /// Whether its page looks the same on every screen: it has none, or one that is
  /// a single [CustomPaint] and takes nothing from its context. Any other widget
  /// may look up the theme, the text size or high contrast.
  bool get hasPlainPage {
    final page = this.page;
    if (page == null) return true;
    try {
      final drawing = page(const _NoContext());
      return drawing.runtimeType == CustomPaint &&
          (drawing as CustomPaint).child == null;
    } on Object {
      return false;
    }
  }
}

/// Fails for who takes anything from it.
class _NoContext implements BuildContext {
  const _NoContext();

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError("This page takes something from its context");
}

/// What a space shows until it can show itself, when a talk opens with it: the
/// picture of that moment from an earlier time, when there is one of exactly
/// that.
class Opening {
  /// Looks in [_kept] for the picture of [look]. Where that takes a while, it
  /// tells [_changed] once it knows.
  Opening(this._kept, this.look, this._changed) {
    switch (_kept.find(look)) {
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

  final FirstPicture _kept;
  final VoidCallback _changed;

  /// Everything besides the code that decides what the space shows first.
  final String look;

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

  /// The space shows itself from now on, and still as it opened. What [draw]
  /// draws on a canvas of [size] is kept for the next time when there was no
  /// picture, with [ratio] dots per pixel.
  void end(Size size, double ratio, void Function(Canvas canvas) draw) {
    if (_hasNone && _kept.keeps) {
      final recorder = ui.PictureRecorder();
      draw(Canvas(recorder)..scale(ratio));
      final drawn = recorder.endRecording();
      unawaited(
        drawn
            .toImage(
              max(1, (size.width * ratio).round()),
              max(1, (size.height * ratio).round()),
            )
            .then((image) => _kept.keep(look, image))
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
