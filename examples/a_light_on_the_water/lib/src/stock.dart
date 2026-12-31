import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "ocean.dart";

/// What the film draws with besides its solids, read once.
class Stock {
  const Stock._(this.ocean, this.graphite);

  final Ocean ocean;

  /// What a pencil leaves on the paper, and smaller copies of it.
  final List<ui.Image> graphite;

  /// The stock, or null until it is read.
  static Stock? ready;

  static Future<void>? _reading;

  static Future<void> read() =>
      _reading ??= _read().onError<Object>((error, stack) {
        _reading = null;
        Error.throwWithStackTrace(error, stack);
      });

  static Future<void> _read() async {
    final program = _found("shaders/ocean.frag", ui.FragmentProgram.fromAsset);
    final [waves, grain] = await Future.wait([
      for (final name in ["waves", "paper"]) _picture(name),
    ]);
    ready = Stock._(
      Ocean(await program, _wrapped(waves), _wrapped(grain)),
      await _smaller(await _picture("graphite")),
    );
  }

  /// The tiles repeat, and a sampler does not, so a copy carries one dot of
  /// the other side along every edge.
  static ui.Image _wrapped(ui.Image tile) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final side = tile.width.toDouble();
    for (final x in [-1, 0, 1]) {
      for (final y in [-1, 0, 1]) {
        canvas.drawImage(
          tile,
          Offset(1 + x * side, 1 + y * side),
          Paint()..blendMode = BlendMode.src,
        );
      }
    }
    return recorder.endRecording().toImageSync(tile.width + 2, tile.width + 2);
  }

  /// [full] and four copies, each half the size of the one before.
  static Future<List<ui.Image>> _smaller(ui.Image full) async {
    final sizes = [full];
    for (var i = 0; i < 4; i++) {
      final from = sizes.last;
      final size = Size(from.width / 2, from.height / 2);
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawImageRect(
        from,
        Offset.zero & Size(from.width * 1.0, from.height * 1.0),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      );
      sizes.add(
        await recorder.endRecording().toImage(
          size.width.round(),
          size.height.round(),
        ),
      );
    }
    return sizes;
  }

  static Future<ui.Image> _picture(String name) async {
    final data = await _found("assets/$name.png", rootBundle.load);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }

  /// Assets carry the name of this package, except in its own tests.
  static Future<T> _found<T>(
    String key,
    Future<T> Function(String) load,
  ) async {
    try {
      return await load("packages/a_light_on_the_water/$key");
    } on Exception catch (_) {
      return load(key);
    } on FlutterError catch (_) {
      return load(key);
    }
  }
}
