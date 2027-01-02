import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/presentor_timing.dart";

/// Why 3D is drawn without a graphics card: [reason], part of a sentence.
class NoCard implements Exception {
  /// Creates the exception for [reason].
  const NoCard(this.reason);

  /// What is in the way.
  final String reason;

  @override
  String toString() => "No graphics card to draw on: $reason";
}

/// The graphics card of this computer, for an app that shows no window.
///
/// Flutter's engine draws on a card on every system. Only on Linux it also asks
/// for a screen, though nothing shows there: the one of the desktop that runs,
/// or else one that `weston` makes up for the time of the run.
class GraphicsCard {
  GraphicsCard._(this._ofScreen, [this._screen, this._folder]);

  /// What the app needs to know of the screen and the card, as environment
  /// variables.
  Map<String, String> get environment => {..._ofScreen, ..._ofCard};

  final Map<String, String> _ofScreen;

  /// Keeps an AMD card on Linux from losing depth, as the runner of a launcher
  /// that is set up for 3D does by itself. Why, and when it can go, is in
  /// `amd_lost_depth.h` of that runner.
  static Map<String, String> get _ofCard {
    const name = "AMD_DEBUG";
    if (!Platform.isLinux || Platform.environment.containsKey(name)) {
      return const {};
    }
    final cards = Directory("/sys/class/drm");
    if (!cards.existsSync()) return const {};
    final hasAmd = cards
        .listSync()
        .map((card) => File(p.join(card.path, "device", "vendor")))
        .where((file) => file.existsSync())
        .any((file) => file.readAsStringSync().trim() == "0x1002");
    return hasAmd ? const {name: "nohyperz"} : const {};
  }

  final Process? _screen;
  final Directory? _folder;

  /// Finds the card. Give it back with [close].
  ///
  /// Throws a [NoCard] when there is none to draw on.
  static Future<GraphicsCard> find() async {
    if (!Platform.isLinux) return GraphicsCard._(const {});
    if (!_hasLinuxCard) {
      throw const NoCard("this computer shows none in /dev/dri");
    }
    final environment = Platform.environment;
    bool has(String name) => (environment[name] ?? "").isNotEmpty;
    if (has("WAYLAND_DISPLAY") || has("DISPLAY")) {
      return GraphicsCard._(const {});
    }
    if (_desktopScreen() case final screen?) {
      return GraphicsCard._({
        "XDG_RUNTIME_DIR": screen.parent.path,
        "WAYLAND_DISPLAY": p.basename(screen.path),
      });
    }
    return _madeUp();
  }

  static bool get _hasLinuxCard {
    final folder = Directory("/dev/dri");
    if (!folder.existsSync()) return false;
    return folder
        .listSync()
        .where((entry) => p.basename(entry.path).startsWith("renderD"))
        .any((entry) => _opens(entry.path));
  }

  static bool _opens(String path) {
    try {
      File(path).openSync().closeSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// The screen of a desktop of this user, for a shell that was not started
  /// from it, such as one over ssh.
  static FileSystemEntity? _desktopScreen() {
    final own = Platform.environment["XDG_RUNTIME_DIR"];
    final users = Directory("/run/user");
    final folders = [
      if (own != null && own.isNotEmpty) Directory(own),
      if (users.existsSync()) ...users.listSync().whereType<Directory>(),
    ];
    final name = RegExp(r"^wayland-\d+$");
    for (final folder in folders) {
      try {
        for (final entry in folder.listSync()) {
          if (name.hasMatch(p.basename(entry.path))) return entry;
        }
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  static Future<GraphicsCard> _madeUp() async {
    const name = "presentor";
    final Process process;
    final folder = Directory.systemTemp.createTempSync("presentor_screen");
    final log = File(p.join(folder.path, "log"));
    try {
      final version = await Process.run("weston", ["--version"]);
      final major = int.tryParse(
        RegExp(r"\d+").firstMatch("${version.stdout}")?.group(0) ?? "",
      );
      process = await Process.start(
        "weston",
        [
          "--backend=headless-backend.so",
          if (major != null && major < 12) "--use-gl" else "--renderer=gl",
          ...["--socket=$name", "--no-config", "--idle-time=0"],
          ...["--log=${log.path}"],
        ],
        environment: {"XDG_RUNTIME_DIR": folder.path},
      );
    } on ProcessException {
      folder.deleteSync(recursive: true);
      throw const NoCard(
        "on Linux it takes a screen. Run this in a desktop session, or "
        "install weston, which makes up a screen that nobody sees",
      );
    }
    process
      ..stdout.drain<void>().ignore()
      ..stderr.drain<void>().ignore();
    final card = GraphicsCard._(
      {
        "XDG_RUNTIME_DIR": folder.path,
        "WAYLAND_DISPLAY": name,
        "GDK_BACKEND": "wayland",
      },
      process,
      folder,
    );
    final screen = p.join(folder.path, name);
    final since = Stopwatch()..start();
    while (FileSystemEntity.typeSync(screen) == FileSystemEntityType.notFound) {
      if (since.elapsed > 10.seconds) {
        await card.close();
        throw const NoCard("weston did not make up a screen");
      }
      await Future<void>.delayed(20.ms);
    }
    return card;
  }

  /// Lets go of what [find] started.
  Future<void> close() async {
    final screen = _screen;
    if (screen != null) {
      screen.kill();
      await screen.exitCode;
    }
    if (_folder case final folder? when folder.existsSync()) {
      folder.deleteSync(recursive: true);
    }
  }
}
