import "dart:async";
import "dart:convert";
import "dart:ui" as ui;

import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// The [FirstPictures] of one talk, as PNG files. Those of the moments that may
/// come next are decoded ahead, so that they show at once.
abstract class StoredPictures implements FirstPictures {
  /// The name of the file of each picture that is still true, by its look.
  Future<Map<String, String>> readFiles();

  /// The PNG [file].
  Future<Uint8List> read(String file);

  /// Keeps [png] as the picture of [look].
  Future<void> write(String look, Uint8List png);

  Future<Map<String, String>>? _files;
  Set<String> _moments = const {};
  final _pictures = <String, ui.Image>{};
  final _loading = <String, Future<void>>{};
  final _opened = Completer<void>();
  bool _isFollowed = false;

  /// How many frames a talk may take to ask for the picture it opens with.
  static const _frames = 4;

  /// Ends once it is known what the talk opens with: its picture can be shown,
  /// or there is none to wait for.
  Future<void> get opened => _opened.future;

  Future<Map<String, String>> _readFiles() async {
    try {
      return await readFiles();
    } on Object catch (error) {
      debugPrint("opening: cannot read the first pictures: $error");
      return const {};
    }
  }

  @override
  void expect(Set<String> moments) {
    _moments = moments;
    unawaited(_prepare());
    if (_isFollowed) return;
    _isFollowed = true;
    unawaited(_openWithout());
  }

  /// Drops what it holds and looks again at what is still true, such as when
  /// the code of the running app has changed.
  void forget() {
    _letGo(_pictures.keys.toList());
    _files = null;
    if (_moments.isNotEmpty) unawaited(_prepare());
  }

  Future<void> _openWithout() async {
    for (var frame = 0; frame < _frames; frame++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (_loading.isEmpty) _open();
  }

  void _open() {
    if (!_opened.isCompleted) _opened.complete();
  }

  bool _isExpected(String look) =>
      _moments.any((moment) => look.startsWith("$moment/"));

  Future<void> _prepare() async {
    final reading = _files = _readFiles();
    final files = await reading;
    if (!identical(reading, _files)) return;
    _letGo([
      for (final look in _pictures.keys)
        if (!_isExpected(look) || !files.containsKey(look)) look,
    ]);
    await Future.wait([
      for (final MapEntry(key: look, value: file) in files.entries)
        if (_isExpected(look)) _load(look, file),
    ]);
  }

  void _letGo(List<String> looks) {
    for (final look in looks) {
      _pictures.remove(look)?.dispose();
    }
  }

  Future<void> _load(String look, String file) async {
    if (_pictures.containsKey(look)) return;
    await (_loading[look] ??= _decode(look, file));
  }

  Future<void> _decode(String look, String file) async {
    try {
      final codec = await ui.instantiateImageCodec(await read(file));
      final frame = await codec.getNextFrame();
      codec.dispose();
      _pictures[look] = frame.image;
    } on Object catch (error) {
      debugPrint("opening: cannot read $file: $error");
    } finally {
      unawaited(_loading.remove(look));
    }
  }

  @override
  FutureOr<ui.Image?> find(FirstLook look) {
    final key = "$look";
    final picture = _pictures[key];
    if (picture == null) return _find(key);
    _open();
    return picture.clone();
  }

  Future<ui.Image?> _find(String look) async {
    try {
      final files = await (_files ??= _readFiles());
      if (files[look] case final file?) await _load(look, file);
      return _pictures[look]?.clone();
    } finally {
      _open();
    }
  }

  @override
  void keep(FirstLook look, ui.Image picture) =>
      unawaited(_keep("$look", picture));

  Future<void> _keep(String look, ui.Image picture) async {
    try {
      final png = await picture.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) return;
      await write(look, png.buffer.asUint8List());
      _files = null;
    } on Object catch (error) {
      debugPrint("opening: cannot keep the first picture: $error");
    } finally {
      picture.dispose();
    }
  }
}

/// The pictures `presentor build` put among the assets of an app. Its code does
/// not change, so they stay as they are.
class BundledPictures extends StoredPictures {
  /// Those of [talk], made from the sources [stamp] stands for, in [bundle] or
  /// among the assets of the running app.
  BundledPictures(this.talk, {required this.stamp, this.bundle});

  /// The folder of the pictures of every talk among the assets of the app.
  static const asset = "presentor_first_pictures";

  /// The id of the talk.
  final String talk;

  /// What stands for the sources of the app.
  final String stamp;

  /// Where the assets are.
  final AssetBundle? bundle;

  AssetBundle get _bundle => bundle ?? rootBundle;

  late final Future<Map<String, String>> _all = () async {
    final index = FirstPictureIndex.fromJson(
      jsonDecode(
        await _bundle.loadString(
          "$asset/$talk/${FirstPictureIndex.file}",
          cache: false,
        ),
      ),
    );
    return index.stamp == stamp ? index.files : const <String, String>{};
  }();

  @override
  Future<Map<String, String>> readFiles() => _all;

  @override
  Future<Uint8List> read(String file) async =>
      (await _bundle.load("$asset/$talk/$file")).buffer.asUint8List();

  @override
  Future<void> write(String look, Uint8List png) async {}
}
