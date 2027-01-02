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

/// Finds a card to draw on, as [GraphicsCard.find] does.
typedef FindCard = Future<GraphicsCard> Function({bool onDesktop});

/// The graphics card of this computer, for an app that shows no window.
///
/// Flutter's engine draws on a card on every system. Only on Linux it also asks
/// for a screen, though nothing shows there: the one of the desktop that runs,
/// or else one that `weston` makes up for as long as the app is open.
class GraphicsCard {
  GraphicsCard._(this._ofScreen, [this._screen]);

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

  /// Whether the app draws on the screen of the one who works here, which can
  /// refuse it. On Linux it can have a screen of its own instead.
  bool get isOfDesktop => Platform.isLinux && _screen == null;

  /// Finds the card. Give it back with [close]. Without [onDesktop] the app gets
  /// a screen of its own where it takes one.
  ///
  /// Throws a [NoCard] when there is none to draw on.
  static Future<GraphicsCard> find({bool onDesktop = true}) async {
    if (!Platform.isLinux) return GraphicsCard._(const {});
    if (!_hasLinuxCard) {
      throw const NoCard("this computer shows none in /dev/dri");
    }
    final desktop = onDesktop ? await desktopOf(Platform.environment) : null;
    return desktop == null ? _madeUp() : GraphicsCard._(desktop);
  }

  static bool get _hasLinuxCard {
    try {
      return Directory("/dev/dri")
          .listSync()
          .where((entry) => p.basename(entry.path).startsWith("renderD"))
          .any((entry) => _opens(entry.path));
    } on FileSystemException {
      return false;
    }
  }

  static bool _opens(String path) {
    try {
      File(path).openSync().closeSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// What an app needs on top of [environment], the variables of a shell on
  /// Linux, to reach the desktop of the one who works there. Null when they have
  /// no desktop on this computer that answers.
  ///
  /// A shell can name a desktop that is gone, or none while there is one, such
  /// as one over ssh. A screen of another computer does not count, as its card is
  /// not here.
  static Future<Map<String, String>?> desktopOf(
    Map<String, String> environment,
  ) async {
    final folder = environment["XDG_RUNTIME_DIR"] ?? "";
    final named = environment["WAYLAND_DISPLAY"] ?? "";
    if (named.isNotEmpty && await _answers(p.join(folder, named))) {
      return const {};
    }
    final display = RegExp(
      r"^(?:unix)?:(\d+)",
    ).firstMatch(environment["DISPLAY"] ?? "");
    if (display != null && await _answers("/tmp/.X11-unix/X${display[1]}")) {
      return const {"GDK_BACKEND": "x11"};
    }
    if (folder.isEmpty) return null;
    try {
      for (final entry in Directory(folder).listSync()) {
        final name = p.basename(entry.path);
        if (!_desktopName.hasMatch(name)) continue;
        if (await _answers(entry.path)) return {"WAYLAND_DISPLAY": name};
      }
    } on FileSystemException {
      return null;
    }
    return null;
  }

  static final _desktopName = RegExp(r"^wayland-\d+$");

  /// Whether a screen listens at [path].
  static Future<bool> _answers(String path) async {
    final address = InternetAddress(path, type: InternetAddressType.unix);
    try {
      (await Socket.connect(address, 0, timeout: 2.seconds)).destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  /// Runs a program until this process closes its input or ends in any way, and
  /// then takes away the folder that it is given before the program.
  static const _asLongAsWe = r"""
folder=$1
shift
"$@" &
screen=$!
read -r _
kill $screen
(sleep 5; kill -9 $screen) &
late=$!
wait $screen
kill $late
rm -rf "$folder"
""";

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
        "sh",
        [
          ...["-c", _asLongAsWe, "sh", folder.path, "weston"],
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
    final card = GraphicsCard._({
      "XDG_RUNTIME_DIR": folder.path,
      "WAYLAND_DISPLAY": name,
      "GDK_BACKEND": "wayland",
    }, process);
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

  /// Lets go of what [find] started, and waits until that is gone.
  Future<void> close() async {
    final screen = _screen;
    if (screen == null) return;
    await screen.stdin.close().catchError((_) {});
    await screen.exitCode;
  }
}
