import "dart:async";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

import "airframe.dart";
import "knee.dart";
import "ocean.dart";
import "plate.dart";
import "sheet.dart";
import "solid.dart";

/// The white dot in the colours of the planes.
const planeWhite = Offset((900 + 9 * 80 + 40) / 2048, 1560 / 2048);

/// The white dot in the colours of the cockpit.
const cockpitWhite = Offset(4.5 / 8, .5 / 8);

const _solids = ["short_strut", "nose", "cockpit"];

/// Everything that was traced: the pilot's seat from the seat, from over the
/// chart and from close to the dial, and the wing from above.
const _plates = {
  "seat": [
    "nose",
    "posts",
    "room",
    "coaming",
    "pod",
    "shins",
    "legs",
    "stick",
    "writing",
  ],
  "dial": ["nose", "posts", "room", "coaming", "pod", "needle", "pane"],
  "wing": ["boom", "wing", "strut"],
  "lap": ["room", "coaming", "shins", "legs", "stick"],
  "night": ["nose", "posts"],
};

/// The layers whose light never changes, so it is in their colours.
const _settled = {
  "dial_pane",
  "wing_boom",
  "wing_wing",
  "wing_strut",
  "night_nose",
  "night_posts",
};

/// Everything the film draws with, read once.
class Stock {
  const Stock._({
    required this.ocean,
    required this.plane,
    required this.planeFar,
    required this.shortStrut,
    required this.nose,
    required this.cockpit,
    required this.first,
    required this.second,
    required this.lone,
    required this.dark,
    required this.paint,
    required this.metal,
    required this.graphite,
    required this.seat,
    required this.dial,
    required this.wing,
    required this.lap,
    required this.night,
    required this.sheet,
  });

  final Ocean ocean;

  /// The whole plane, and in fewer pieces for from far away and its shadow.
  final Airframe plane;
  final Airframe planeFar;

  /// The two that come in together, and the first of them once it flies on
  /// alone and has the sun on its other side.
  final Coat first;
  final Coat second;
  final Coat lone;

  /// The colours of the first before the sun is up.
  final Coat dark;

  /// The one between the wing and its long strut, for close by.
  final Solid shortStrut;

  /// The outside as the pilot sees it, and the frame of the canopy around the seat.
  final Solid nose;
  final Solid cockpit;

  /// Everything around the pilot by day, taken from the seat, from close to the
  /// dial and, for what lies around the chart, from right over it.
  final Map<String, Plate> seat;
  final Map<String, Plate> lap;

  /// The posts and the nose as the pilot sees them at night.
  final Map<String, Plate> night;
  final Map<String, Plate> dial;

  /// The left wing from close by, and the strut over it.
  final Map<String, Plate> wing;

  /// The colours of the plane without any light.
  final Skin paint;
  final Skin metal;

  /// What a pencil leaves on the paper.
  final Skin graphite;

  /// The chart on the knee.
  final Print sheet;

  /// Draws a dot with every large picture. The first time one is used takes
  /// long, and this does it while nothing moves and where nobody sees it.
  void touch(Canvas canvas) {
    for (final view in [night, wing, lap, seat, dial]) {
      for (final plate in view.values) {
        plate.touch(canvas);
      }
    }
    for (final picture in [
      for (final skin in [paint, metal, graphite]) ...skin.sizes,
      for (final coat in [first, second, lone, dark]) ...coat.pictures,
    ]) {
      canvas.drawImageRect(
        picture,
        Offset.zero & Size(picture.width * 1.0, picture.height * 1.0),
        const Rect.fromLTWH(0, 0, 2, 2),
        Paint()..filterQuality = FilterQuality.low,
      );
    }
  }

  /// The stock once it is read; the picture waits for it.
  static final ready = ValueNotifier<Stock?>(null);

  static Future<Stock>? _reading;

  static Future<Stock> read() => _reading ??= _read();

  static Future<Stock> _read() async {
    final solids = Future.wait([
      for (final name in _solids) _found("assets/$name.mesh", rootBundle.load),
    ]);
    final shapes = Future.wait([
      for (final name in ["airframe", "airframe_far"])
        _found("assets/$name.mesh", rootBundle.load),
    ]);
    final skins = Future.wait([
      for (final name in ["plane", "cockpit", "graphite"])
        _picture(name).then(Skin.of),
    ]);
    final tiles = Future.wait([_picture("waves"), _picture("paper")]);
    final program = await _program("ocean");
    final [waves, grain] = await tiles;
    final read = [for (final data in await solids) Solid.read(data)];
    final [paint, metal, graphite] = await skins;
    final [shortStrut, nose, cockpit] = read;
    final [plane, planeFar] = [
      for (final data in await shapes) Airframe.read(data),
    ];
    final [first, second, lone, dark] = await _coats();
    final lantern = Lantern(await _program("plate"));
    final light = _picture("sheet_shade", "webp");
    final [seat, dial, wing, lap, night] = await Future.wait([
      for (final MapEntry(:key, :value) in _plates.entries)
        _seen(key, value, lantern),
    ]);
    return ready.value = Stock._(
      ocean: Ocean(program, _wrapped(waves), _wrapped(grain)),
      plane: plane,
      planeFar: planeFar,
      shortStrut: shortStrut,
      nose: nose,
      cockpit: cockpit,
      seat: seat,
      dial: dial,
      wing: wing,
      lap: lap,
      night: night,
      first: first,
      second: second,
      lone: lone,
      dark: dark,
      paint: paint,
      metal: metal,
      graphite: graphite,
      sheet: await Knee.print(grain, await light, lantern),
    );
  }

  static Future<List<Coat>> _coats() async {
    final program = await _program("coat");
    final [ways, places, ...paints] = await Future.wait([
      for (final name in ["ways", "places", "first", "second", "lone", "night"])
        _picture("airframe_$name", "webp"),
    ]);
    return [
      for (final paint in paints) await Coat.of(paint, ways, places, program),
    ];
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

  static Future<ui.FragmentProgram> _program(String name) =>
      _found("shaders/$name.frag", ui.FragmentProgram.fromAsset);

  static Future<Map<String, Plate>> _seen(
    String view,
    List<String> layers,
    Lantern lantern,
  ) async => Map.fromIterables(
    layers,
    await Future.wait([
      for (final layer in layers) _plate("${view}_$layer", lantern),
    ]),
  );

  static Future<Plate> _plate(String name, Lantern lantern) async {
    final shape = _found("assets/$name.plate", rootBundle.load);
    final picture = _picture(name, "webp");
    final shades = _settled.contains(name)
        ? null
        : await _picture("${name}_shade", "webp");
    return Plate.read(await shape, await picture, shades, lantern);
  }

  static Future<ui.Image> _picture(String name, [String kind = "png"]) async {
    final data = await _found("assets/$name.$kind", rootBundle.load);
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
