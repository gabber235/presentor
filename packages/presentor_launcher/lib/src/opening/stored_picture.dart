import "dart:async";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// The [FirstPicture] of one talk, kept as a file ([KeptPicture]).
abstract class StoredPicture implements FirstPicture {
  /// The picture of an app that [stamp] stands for.
  StoredPicture(this.stamp);

  /// What stands for the code, the assets and the defines of the running app.
  final String stamp;

  /// The file ([KeptPicture.toBytes]), or null when there is none.
  Future<Uint8List?> read();

  /// Whether the running code is still that of the app [stamp] stands for.
  Future<bool> get isAsBuilt;

  /// Puts the file [bytes] in place of what there was.
  Future<void> write(Uint8List bytes);

  _Reading? _reading;
  bool _isStopped = false;

  /// Reads the picture ahead, so that the first frame has it. Ends once it is
  /// known whether there is one.
  Future<void> load() async {
    if (!_isStopped) await (_reading ??= _Reading(_read())).done;
  }

  /// Lets go of a picture that was read and that nothing asked for.
  void release() {
    _reading?.drop();
    _reading = null;
  }

  /// The code of the running app has changed, so from now on this finds and
  /// keeps nothing.
  void stop() {
    _isStopped = true;
    release();
  }

  /// The picture as a PNG file, for a list of talks. It is there as well when
  /// the code or the screen has changed since, and null when the talk never
  /// opened.
  Future<Uint8List?> glance() async {
    try {
      final bytes = await read();
      return bytes == null ? null : KeptPicture.fromBytes(bytes).png;
    } on Object catch (error) {
      debugPrint("Presentor couldn't read the opening picture.\n$error");
      return null;
    }
  }

  Future<_Found?> _read() async {
    try {
      final bytes = await read();
      if (bytes == null) return null;
      final kept = KeptPicture.fromBytes(bytes);
      if (kept.stamp != stamp || !await isAsBuilt) return null;
      final codec = await ui.instantiateImageCodec(kept.png);
      try {
        return (look: kept.look, image: (await codec.getNextFrame()).image);
      } finally {
        codec.dispose();
      }
    } on Object catch (error) {
      debugPrint(
        "Presentor couldn't read the opening picture. You can keep "
        "presenting.\n$error",
      );
      return null;
    }
  }

  @override
  FutureOr<ui.Image?> find(String look) {
    if (_isStopped) return null;
    final reading = _reading ??= _Reading(_read());
    if (reading.isDone) return _take(reading, look);
    return reading.done.then((_) => _take(reading, look));
  }

  /// The next time that the talk opens, the file is read again.
  ui.Image? _take(_Reading reading, String look) {
    final image = reading.take(look);
    if (reading.isEmpty && identical(reading, _reading)) _reading = null;
    return image;
  }

  @override
  void keep(String look, ui.Image picture) => unawaited(_keep(look, picture));

  Future<void> _keep(String look, ui.Image picture) async {
    release();
    try {
      final png = await picture.toByteData(format: ui.ImageByteFormat.png);
      if (png == null || !await isAsBuilt || _isStopped) return;
      await write(
        KeptPicture(
          stamp: stamp,
          look: look,
          png: Uint8List.sublistView(png),
        ).toBytes(),
      );
    } on Object catch (error) {
      debugPrint(
        "Presentor couldn't save the opening picture. You can keep "
        "presenting.\n$error",
      );
    } finally {
      picture.dispose();
    }
  }
}

typedef _Found = ({String look, ui.Image image});

/// One time that the picture is read. Who asks for it takes it along.
class _Reading {
  _Reading(Future<_Found?> reads) {
    done = reads.then((found) {
      isDone = true;
      if (_isDropped) return found?.image.dispose();
      _found = found;
    });
  }

  late final Future<void> done;
  bool isDone = false;
  bool _isDropped = false;
  _Found? _found;

  bool get isEmpty => _found == null;

  ui.Image? take(String look) {
    final found = _found;
    if (found == null || found.look != look) return null;
    _found = null;
    return found.image;
  }

  void drop() {
    _isDropped = true;
    _found?.image.dispose();
    _found = null;
  }
}

/// The picture `presentor build` put among the assets of an app. Its code does
/// not change, and it makes no other.
class BundledPicture extends StoredPicture {
  /// That of [talk] in [bundle], or among the assets of the running app.
  BundledPicture(this.talk, super.stamp, {this.bundle});

  /// The id of the talk.
  final String talk;

  /// Where the assets are.
  final AssetBundle? bundle;

  @override
  bool get keeps => false;

  @override
  Future<bool> get isAsBuilt async => true;

  @override
  Future<Uint8List?> read() async {
    final assets = bundle ?? rootBundle;
    final name = KeptPicture.assetOf(talk);
    final manifest = await AssetManifest.loadFromAssetBundle(assets);
    if (!manifest.listAssets().contains(name)) return null;
    return Uint8List.sublistView(await assets.load(name));
  }

  @override
  Future<void> write(Uint8List bytes) async {}
}
