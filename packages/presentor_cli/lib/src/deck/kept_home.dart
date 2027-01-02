import "dart:convert";
import "dart:io";
import "dart:math";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_timing/presentor_timing.dart";

/// How a command gets to the keeper of an app: the [port] on this computer where
/// it listens, the [key] that the command has to give, and the [sign] by which
/// the keeper shows that it is the one.
typedef KeptDoor = ({int port, String key, String sign});

/// The folder of one app that stays open, in the folder of the app it was built
/// as.
///
/// Every account of a computer can reach a port of it. So what opens the door is
/// in a folder that only the account of the presenter can read.
class KeptHome {
  /// The home in [folder].
  KeptHome(this.folder);

  /// Makes a home for an app of [built]. Nothing of it is left when that fails.
  ///
  /// Throws a [NoCard] when a link is in its place.
  factory KeptHome.make(BuiltApp built, {required Duration patience}) {
    final all = _allIn(built.place);
    if (FileSystemEntity.isLinkSync(all.path)) {
      throw NoCard("${all.path} is a link, so the app cannot be kept there");
    }
    final name = "$pid-${DateTime.now().microsecondsSinceEpoch}";
    final home = KeptHome(Directory(p.join(all.path, name)));
    Directory? private;
    try {
      home.folder.createSync(recursive: true);
      private = Directory.systemTemp.createTempSync("presentor_app");
      final keys = {
        ...{"key": _secret(), "sign": _secret()},
        "home": home._place,
      };
      private._put(_keys, jsonEncode(keys));
      home.folder._put(
        _settings,
        jsonEncode({
          "app": built.toJson(),
          "patience": patience.inMilliseconds,
          "path": _path,
          "private": private.path,
        }),
      );
      return home;
    } on Object {
      private?._forget(const [_port, _keys]);
      home.remove();
      rethrow;
    }
  }

  /// The homes of the apps that run from [place], by the names that [make] gives
  /// them. Whatever else is between them is not ours, and neither is what is
  /// behind a link.
  static List<KeptHome> allIn(Directory place) {
    final folder = _allIn(place);
    if (FileSystemEntity.isLinkSync(folder.path) || !folder.existsSync()) {
      return const [];
    }
    return [
      for (final home
          in folder.listSync(followLinks: false).whereType<Directory>())
        if (_name.hasMatch(p.basename(home.path))) KeptHome(home),
    ];
  }

  /// Takes the folder for the homes out of [place]. False when something is
  /// still in it, or when it is not ours.
  static bool clear(Directory place) {
    final folder = _allIn(place);
    final type = FileSystemEntity.typeSync(folder.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return true;
    return type == FileSystemEntityType.directory && folder._deleteIfEmpty();
  }

  static Directory _allIn(Directory place) =>
      Directory(p.join(place.path, _all));

  /// Whether [folder], in the place of an app, is the one with the homes.
  static bool isAll(Directory folder) => p.basename(folder.path) == _all;

  static final _name = RegExp(r"^\d+-\d{16,}$");
  static const _all = "open";
  static const _code = "main.dart";
  static const _life = "lock";
  static const _settings = "app.json";
  static const _keys = "keys.json";
  static const _port = "port";

  static String get _path => Platform.environment["PATH"] ?? "";

  static String _secret() {
    final random = Random.secure();
    return base64Url.encode([for (var i = 0; i < 32; i++) random.nextInt(256)]);
  }

  /// The folder itself.
  final Directory folder;

  /// The Dart file that the app runs.
  File get code => File(p.join(folder.path, _code));

  File get _lock => File(p.join(folder.path, _life));

  File get _about => File(p.join(folder.path, _settings));

  late final Map<Object?, Object?> _said = _about._map;

  /// The app that lives here.
  BuiltApp get app => BuiltApp.fromJson(_said["app"]! as Map<String, Object?>);

  /// How long the app stays when nobody asks for it.
  Duration get patience => (_said["patience"]! as int).ms;

  /// Whether the app finds the same programs as this process does.
  bool get hasSamePath => _said["path"] == _path;

  /// Whether the home is still there.
  bool get isThere => _about.existsSync();

  /// The way in, or null while the keeper is not ready for anyone.
  KeptDoor? get door {
    final private = isThere ? _private : null;
    if (private == null) return null;
    final port = File(p.join(private.path, _port));
    if (!port.existsSync()) return null;
    final (:key, :sign) = keys!;
    return (port: int.parse(port.readAsStringSync()), key: key, sign: sign);
  }

  /// The two secrets of the door, or null when they are not there.
  ({String key, String sign})? get keys => switch (_private?._keysIn) {
    {"key": final String key, "sign": final String sign} => (
      key: key,
      sign: sign,
    ),
    _ => null,
  };

  /// Opens the door at [port].
  ///
  /// Throws a [StateError] when the home is gone.
  void openAt(int port) {
    final private = _private;
    if (private == null) throw StateError("The home of the app is gone.");
    private._put(_port, "$port");
  }

  /// Shows that the keeper lives, until the lock it gives is closed or the
  /// process ends in any way.
  RandomAccessFile keep() => _lock.openSync(mode: FileMode.append)..lockSync();

  /// Whether nobody lives here: the keeper ended, or never came. Ask only while
  /// no other command makes homes, as one that was just made has no keeper yet.
  bool get isLeft {
    if (!_lock.existsSync()) return true;
    final lock = _lock.openSync(mode: FileMode.append);
    try {
      lock.lockSync();
      return true;
    } on FileSystemException {
      return false;
    } finally {
      lock.closeSync();
    }
  }

  /// Takes away what the home and its private folder hold of ours, and then each
  /// of them when nothing else is in it.
  void remove() {
    _private?._forget(const [_port, _keys]);
    folder._forget(const [_code, _life, _settings]);
  }

  /// Where the home is, however one came there. It stays what it was once the
  /// home is gone.
  late final String _place = folder.resolveSymbolicLinksSync();

  /// The folder for what only this account may read, in the temporary folder of
  /// the system, as not every other disk can keep that from others.
  ///
  /// Null unless its keys say that it was made for this home. A home that was
  /// copied, and one that is damaged, can name the folder of another or any other
  /// folder, which is not ours to read or to remove.
  Directory? get _private {
    try {
      final said = _said["private"];
      if (said is! String || !FileSystemEntity.isDirectorySync(said)) {
        return null;
      }
      final private = Directory(said);
      return private._keysIn["home"] == _place ? private : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }
}

extension on File {
  /// The map that it holds as JSON, which is empty when it holds another thing.
  Map<Object?, Object?> get _map => switch (jsonDecode(readAsStringSync())) {
    final Map<Object?, Object?> map => map,
    _ => const {},
  };
}

extension on Directory {
  Map<Object?, Object?> get _keysIn => File(p.join(path, KeptHome._keys))._map;

  static String _partOf(String name) => "$name.part";

  /// Puts [text] in the file [name], which others see whole or not at all.
  void _put(String name, String text) => (File(
    p.join(path, _partOf(name)),
  )..writeAsStringSync(text)).renameSync(p.join(path, name));

  /// Removes the files [names] in it, and then the folder when nothing else is in
  /// it.
  void _forget(List<String> names) {
    for (final name in names) {
      for (final file in [name, _partOf(name)]) {
        try {
          File(p.join(path, file)).deleteSync();
        } on FileSystemException {
          continue;
        }
      }
    }
    _deleteIfEmpty();
  }

  bool _deleteIfEmpty() {
    try {
      deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }
}
