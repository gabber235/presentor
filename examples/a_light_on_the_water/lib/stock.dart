import "dart:async";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "knee.dart";
import "ocean.dart";
import "solid.dart";

/// The white dot in the colours of the planes.
const planeWhite = Offset((900 + 9 * 80 + 40) / 2048, 1560 / 2048);

/// The white dot in the colours of the cockpit.
const cockpitWhite = Offset(4.5 / 8, .5 / 8);

/// The white dot in the colours of the hands.
const handsWhite = Offset(.9975, .9975);

const _solids = [
  "plane",
  "plane_light",
  "nose",
  "cockpit",
  "cabin",
  "stick",
  "writing",
  "needle",
  "pane",
];

/// Everything the film draws with, read once.
class Stock {
  const Stock._({
    required this.ocean,
    required this.plane,
    required this.planeLight,
    required this.nose,
    required this.cockpit,
    required this.first,
    required this.second,
    required this.metal,
    required this.graphite,
    required this.cabin,
    required this.stick,
    required this.writing,
    required this.needle,
    required this.pane,
    required this.hands,
    required this.sheet,
  });

  final Ocean ocean;
  final Solid plane;

  /// The same plane in fewer pieces, for far away and for its shadow.
  final Solid planeLight;

  /// The outside as the pilot sees it, and the frame of the canopy around the seat.
  final Solid nose;
  final Solid cockpit;

  /// Everything around the pilot by day, down to the floor.
  final Solid cabin;

  /// The left hand on the stick, and the right hand with the pencil.
  final Solid stick;
  final Solid writing;

  /// The pointer of the direction finder and the glass over it.
  final Solid needle;
  final Solid pane;
  final Skin first;
  final Skin second;
  final Skin metal;

  /// What a pencil leaves on the paper.
  final Skin graphite;
  final Skin hands;

  /// The chart on the knee.
  final Skin sheet;

  /// The stock once it is read; the picture waits for it.
  static final ready = ValueNotifier<Stock?>(null);

  static Future<Stock>? _reading;

  static Future<Stock> read() => _reading ??= _read();

  static Future<Stock> _read() async {
    final solids = Future.wait([
      for (final name in _solids) _found("assets/$name.mesh", rootBundle.load),
    ]);
    final skins = Future.wait([
      for (final name in ["plane", "plane_two", "cockpit", "graphite", "hands"])
        _picture(name).then(Skin.of),
    ]);
    final tiles = Future.wait([_picture("waves"), _picture("paper")]);
    final program = await _found(
      "shaders/ocean.frag",
      ui.FragmentProgram.fromAsset,
    );
    final [waves, grain] = await tiles;
    final read = [for (final data in await solids) Solid.read(data)];
    final [first, second, metal, graphite, hands] = await skins;
    final [
      plane,
      planeLight,
      nose,
      cockpit,
      cabin,
      stick,
      writing,
      needle,
      pane,
    ] = read;
    final printed = await Knee.print(grain);
    return ready.value = Stock._(
      ocean: Ocean(program, _wrapped(waves), _wrapped(grain)),
      plane: plane,
      planeLight: planeLight,
      nose: nose,
      cockpit: cockpit,
      cabin: cabin,
      stick: stick,
      writing: writing,
      needle: needle,
      pane: pane,
      first: first,
      second: second,
      metal: metal,
      graphite: graphite,
      hands: hands,
      sheet: printed,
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

/// An empty picture that is there as soon as the [Stock] is. Whoever waits for
/// the pictures of a slide, such as the film export, waits for the stock.
class StockImage extends ImageProvider<StockImage> {
  const StockImage();

  @override
  Future<StockImage> obtainKey(ImageConfiguration configuration) =>
      Future.value(this);

  @override
  ImageStreamCompleter loadImage(StockImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load());

  static Future<ImageInfo> _load() async {
    await Stock.read();
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder);
    return ImageInfo(image: await recorder.endRecording().toImage(1, 1));
  }
}
