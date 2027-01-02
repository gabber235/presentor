import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/film_frames.dart";
import "package:presentor_test/src/motion/light_grid.dart";

/// A stage a film shows from a frame on.
class FilmedStage {
  /// The stage at [position] that starts at [frame] of a film at [fps] frames a
  /// second.
  const FilmedStage(this.position, {required this.frame, required this.fps});

  /// The stage.
  final PresentationPosition position;

  /// The first frame of the film that shows it.
  final int frame;

  /// How many frames the film has a second.
  final int fps;

  /// When it starts in the film.
  Duration get time => filmFrameTime(frame, fps);

  /// The stage as JSON, counting from 1.
  Map<String, Object?> toJson() => {
    "slide": position.slide + 1,
    "stage": position.stage + 1,
    "frame": frame,
    "seconds": time.inMilliseconds / 1000,
  };
}

/// How light every frame of a film is ([LightGrid]), which its workers write
/// down stretch by stretch in the folder they share, for a look at its motion
/// once all are drawn.
class FilmLights {
  /// The lights of the film drawn in [folder].
  FilmLights(this.folder);

  /// The folder the workers share.
  final Directory folder;

  /// How wide the pictures are that the grids are made of.
  static const _width = 320;

  /// Light from 0 to 255 in steps this small fits in two bytes.
  static const _steps = 256;

  final _lights = <LightGrid>[];

  /// Adds what [slide], which is [width] wide, shows now.
  Future<void> add(RenderRepaintBoundary slide, {required double width}) async {
    final picture = await slide.toImage(pixelRatio: _width / width);
    try {
      final data = await picture.toByteData(format: ui.ImageByteFormat.rawRgba);
      _lights.add(
        LightGrid.ofRgba(
          data!.buffer.asUint8List(),
          width: picture.width,
          height: picture.height,
        ),
      );
    } finally {
      picture.dispose();
    }
  }

  File _file(String stretch) => File("${folder.path}/$stretch$extension");

  /// How the file of a stretch ends.
  static const extension = ".light";

  /// Writes what was added since the last time down as that of [stretch].
  void finish(String stretch) {
    if (_lights.isEmpty) return;
    final first = _lights.first;
    final values = Uint16List(2 + _lights.length * first.light.length)
      ..[0] = first.columns
      ..[1] = first.rows;
    var at = 2;
    for (final grid in _lights) {
      for (final light in grid.light) {
        values[at++] = (light * _steps).round().clamp(0, 0xFFFF);
      }
    }
    _file(stretch).writeAsBytesSync(values.buffer.asUint8List());
    _lights.clear();
  }

  /// The light of every frame of [stretches], in order.
  Iterable<LightGrid> read(Iterable<String> stretches) sync* {
    for (final stretch in stretches) {
      final values = _file(stretch).readAsBytesSync().buffer.asUint16List();
      final [columns, rows, ...] = values;
      final cells = columns * rows;
      for (var at = 2; at < values.length; at += cells) {
        yield LightGrid(
          Float32List.fromList([
            for (var cell = at; cell < at + cells; cell++)
              values[cell] / _steps,
          ]),
          columns: columns,
          rows: rows,
        );
      }
    }
  }
}
