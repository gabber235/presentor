import "dart:convert";
import "dart:io";
import "dart:math";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_timing/host.dart";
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

  /// Makes a home in [place] for an app that is to run [code].
  factory KeptHome.make(
    BuiltApp built, {
    required String code,
    required Duration patience,
  }) {
    final name = "$pid-${DateTime.now().microsecondsSinceEpoch}";
    final home = KeptHome(Directory(p.join(built.place.path, _all, name)))
      ..folder.createSync(recursive: true)
      ..code.writeAsStringSync(code);
    final private = Directory.systemTemp.createTempSync("presentor_app");
    File(
      p.join(private.path, _keys),
    ).writeAsStringSync(jsonEncode({"key": _secret(), "sign": _secret()}));
    home._settings.replaceWithString(
      jsonEncode({
        "app": built.toJson(),
        "patience": patience.inMilliseconds,
        "path": _path,
        "private": private.path,
      }),
    );
    return home;
  }

  /// The homes of the apps that run from [place].
  static List<KeptHome> allIn(Directory place) {
    final folder = Directory(p.join(place.path, _all));
    if (!folder.existsSync()) return const [];
    return [
      for (final home in folder.listSync().whereType<Directory>())
        KeptHome(home),
    ];
  }

  /// Whether [folder], in the place of an app, is the one with the homes.
  static bool isAll(Directory folder) => p.basename(folder.path) == _all;

  static const _all = "open";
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
  File get code => File(p.join(folder.path, "main.dart"));

  File get _settings => File(p.join(folder.path, "app.json"));

  File get _lock => File(p.join(folder.path, "lock"));

  late final Map<String, Object?> _said =
      jsonDecode(_settings.readAsStringSync()) as Map<String, Object?>;

  /// The app that lives here.
  BuiltApp get app => BuiltApp.fromJson(_said["app"]! as Map<String, Object?>);

  /// How long the app stays when nobody asks for it.
  Duration get patience => (_said["patience"]! as int).ms;

  /// Whether the app finds the same programs as this process does.
  bool get hasSamePath => _said["path"] == _path;

  Directory get _private => Directory(_said["private"]! as String);

  /// Whether the home is still there.
  bool get isThere => _settings.existsSync();

  /// The way in, or null while the keeper is not ready for anyone.
  KeptDoor? get door {
    final file = _portIfKnown;
    if (!isThere || file == null || !file.existsSync()) return null;
    final (:key, :sign) = keys;
    return (port: int.parse(file.readAsStringSync()), key: key, sign: sign);
  }

  bool get _isOpen => _portIfKnown?.existsSync() ?? false;

  File? get _portIfKnown => switch (_privateIfKnown) {
    final private? => File(p.join(private.path, _port)),
    null => null,
  };

  /// The two secrets of the door.
  ({String key, String sign}) get keys {
    final file = File(p.join(_private.path, _keys));
    final keys = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    return (key: keys["key"]! as String, sign: keys["sign"]! as String);
  }

  /// Opens the door at [port].
  void openAt(int port) =>
      File(p.join(_private.path, _port)).replaceWithString("$port");

  /// Shows that the keeper lives, until the lock it gives is closed or the
  /// process ends in any way.
  RandomAccessFile keep() => _lock.openSync(mode: FileMode.append)..lockSync();

  /// Whether nobody lives here any more: the keeper ended, or never came.
  ///
  /// The keeper has its lock before it opens the door. Until then a lock that is
  /// free says nothing, as the keeper may be about to take it.
  bool get isLeft {
    final age = DateTime.now().difference(folder.statSync().changed);
    if (!_isOpen && age < 2.minutes) return false;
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

  /// Takes the home away, also one of another version of Presentor.
  void remove() {
    for (final part in [_privateIfKnown, folder].nonNulls) {
      try {
        part.deleteSync(recursive: true);
      } on FileSystemException {
        continue;
      }
    }
  }

  Directory? get _privateIfKnown {
    try {
      return switch (_said["private"]) {
        final String path => Directory(path),
        _ => null,
      };
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }
}
