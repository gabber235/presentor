import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:network_switch/network_switch.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/pace.dart";
import "package:presentor_3d/src/render/space_view.dart";

/// Plays the talk on a graphics card, for a film or for numbers. Settings
/// come from the environment:
///
/// * `PRESSES`: the seconds at which next is pressed, such as `1,5.5,9`.
/// * `SECONDS`: how long it plays.
/// * `FILM`: the width of the pictures to keep, for a film in even steps of a
///   sixtieth of a second. Without it the talk plays at its real speed.
/// * `OPEN`: a slide and a stage to open directly first, such as `1:1`.
/// * `PLAIN`: puts a slide of plain text before the talk, and `Spaces` in it.
/// * `ROUNDS`: opens the talk, plays it to the room and leaves it again, this
///   many times, and reports the memory after each.
/// * `FROM`: the first second of the film to keep.
/// * `OUT`: the folder for pictures and `report.json`.
Future<void> main() async {
  final binding = _SteadyBinding();
  final out = Directory(_env("OUT", "out"))..createSync(recursive: true);
  final errors = <String>[];
  FlutterError.onError = (details) => errors.add(details.exceptionAsString());
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    errors.add("$error");
    return true;
  };
  final picture = GlobalKey();
  _show(picture);
  await binding.endOfFrame;
  final play = _Play(binding, picture, out);
  final wide = int.tryParse(_env("FILM", ""));
  try {
    final report = switch (wide) {
      _ when _env("ROUNDS", "").isNotEmpty => await play.rounds(),
      null => await play.live(),
      _ => await play.film(wide),
    };
    File("${out.path}/report.json").writeAsStringSync(
      const JsonEncoder.withIndent("  ").convert({...report, "errors": errors}),
    );
  } on Object catch (error, stack) {
    stdout.writeln("FAILED $error\n$stack");
    exit(1);
  }
  stdout.writeln("DONE ${errors.length} errors ${errors.take(3)}");
  exit(errors.isEmpty ? 0 : 1);
}

void _show(GlobalKey picture) => runApp(
  Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(
      key: picture,
      child: DeckApp(
        deck: _env("PLAIN", "").isEmpty
            ? networkSwitchDeck
            : Deck(
                title: networkSwitchDeck.title,
                colors: networkSwitchDeck.colors,
                extensions: const [Spaces()],
                slides: [const _Words(), ...networkSwitchDeck.slides],
              ),
      ),
    ),
  ),
);

/// Something plain that keeps moving, as a list of talks may do.
class _Moving extends StatelessWidget {
  const _Moving();

  @override
  Widget build(BuildContext context) => const Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: CircularProgressIndicator()),
  );
}

class _Words extends Slide {
  const _Words();

  @override
  String get id => "words";

  @override
  Widget build(BuildContext context) =>
      const Center(child: Text("Words", style: TextStyle(fontSize: 90)));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}

String _env(String name, String otherwise) =>
    Platform.environment[name] ?? otherwise;

/// Runs frames one at a time on a clock of its own once it is [isSteady].
class _SteadyBinding extends WidgetsFlutterBinding {
  bool isSteady = false;
  bool _isOpen = false;
  Duration _now = Duration.zero;

  /// Draws the frame [step] after the last one.
  Future<void> advance(Duration step) async {
    _now += step;
    _isOpen = true;
    scheduleFrame();
    await endOfFrame;
  }

  @override
  void scheduleFrame() {
    if (isSteady && !_isOpen) return;
    super.scheduleFrame();
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    if (!isSteady) {
      _now = rawTimeStamp ?? _now;
      return super.handleBeginFrame(rawTimeStamp);
    }
    _isOpen = false;
    super.handleBeginFrame(_now);
  }
}

class _Play {
  _Play(this._binding, this._picture, this._out);

  final _SteadyBinding _binding;
  final GlobalKey _picture;
  final Directory _out;

  late final presses = [
    for (final time in _env("PRESSES", "").split(","))
      if (time.isNotEmpty) double.parse(time),
  ];
  late final seconds = double.parse(_env("SECONDS", "4"));

  RenderRepaintBoundary get _boundary =>
      _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;

  T? _find<T>(T? Function(Element element) of) {
    T? found;
    void visit(Element element) {
      found ??= of(element);
      if (found == null) element.visitChildren(visit);
    }

    (_picture.currentContext! as Element).visitChildren(visit);
    return found;
  }

  Presentor get _presentor => _find(Presentation.maybePresentorOf)!;

  RenderSpace? get _space => _find(
    (element) => switch (element.renderObject) {
      final RenderSpace space => space,
      _ => null,
    },
  );

  void _jump() {
    final at = _env("OPEN", "");
    if (at.isEmpty) return;
    final [slide, stage] = at.split(":").map(int.parse).toList();
    _presentor.jumpTo(PresentationPosition(slide, stage));
  }

  Future<Map<String, Object?>> film(int wide) async {
    Pace.shared.isLive = false;
    _jump();
    while (!(_space?.isWarm ?? false)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    _binding.isSteady = true;
    final from = (double.parse(_env("FROM", "0")) * 60).round();
    const step = Duration(microseconds: 16667);
    for (var i = 0; i < 30; i++) {
      await _binding.advance(step);
    }
    final waiting = <Future<void>>[];
    final left = [...presses];
    for (var frame = 0; frame < seconds * 60; frame++) {
      if (left.isNotEmpty && frame >= left.first * 60) {
        left.removeAt(0);
        _presentor.nextStage();
      }
      await _binding.advance(step);
      if (frame < from) continue;
      final image = await _boundary.toImage(
        pixelRatio: wide / _boundary.size.width,
      );
      waiting.add(
        image.toByteData(format: ui.ImageByteFormat.png).then((data) async {
          image.dispose();
          final name = "${frame - from}".padLeft(4, "0");
          await File(
            "${_out.path}/$name.png",
          ).writeAsBytes(data!.buffer.asUint8List());
        }),
      );
      if (waiting.length < 8) continue;
      await Future.wait(waiting);
      waiting.clear();
      if (frame % 120 == 0) stdout.writeln("film ${frame ~/ 60} s");
    }
    await Future.wait(waiting);
    return {"card": _card};
  }

  /// Opens the talk and leaves it again a number of times.
  Future<Map<String, Object?>> rounds() async {
    final views = <WeakReference<Object>>[];
    final seen = <Map<String, Object?>>[];
    Future<void> note(String when) async {
      await Future<void>.delayed(const Duration(seconds: 3));
      seen.add({
        "when": when,
        "memory MB": (ProcessInfo.currentRss / 1e6).round(),
        "card MB": (_card["drm-total-vram MB"] as double? ?? 0).round(),
        "views alive": views.where((it) => it.target != null).length,
      });
    }

    runApp(const _Moving());
    await note("before");
    _show(_picture);
    for (var round = 1; round <= int.parse(_env("ROUNDS", "1")); round++) {
      if (round > 1) _show(_picture);
      await _binding.endOfFrame;
      while (!(_space?.isWarm ?? false)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      for (var press = 0; press < 2; press++) {
        _presentor.nextStage();
        await Future<void>.delayed(const Duration(seconds: 4));
      }
      views.add(WeakReference(_space!));
      await note("open $round");
      runApp(const _Moving());
      await note("left $round");
    }
    for (var wait = 1; wait <= 3; wait++) {
      await Future<void>.delayed(const Duration(seconds: 27));
      await note("${wait * 30} s later");
    }
    for (var time = 1; time <= 3; time++) {
      _fillMemory();
      await note("Dart cleaned up by force, $time");
    }
    return {"renderer": Platform.environment["RENDERER"], "rounds": seen};
  }

  /// Makes so much garbage that Dart has to clean up, to tell what is still
  /// held from what only waits.
  void _fillMemory() {
    final kept = <List<int>>[];
    for (var turn = 0; turn < 400; turn++) {
      kept.add(List.filled(1 << 17, turn));
      if (kept.length > 40) kept.removeAt(0);
    }
    stdout.writeln("kept ${kept.length}");
  }

  /// Plays at real speed and reports every frame.
  Future<Map<String, Object?>> live() async {
    final timings = <FrameTiming>[];
    SchedulerBinding.instance.addTimingsCallback(timings.addAll);
    _jump();
    final drawn = <double>[];
    final before = _card;
    final watch = Stopwatch()..start();
    final ticks = <double>[];
    void tick(Duration _) {
      ticks.add(watch.elapsedMicroseconds / 1e3);
      _space?.onDrawn ??= () => drawn.add(watch.elapsedMicroseconds / 1e3);
      if (watch.elapsedMilliseconds < seconds * 1000) {
        SchedulerBinding.instance.scheduleFrameCallback(tick);
      }
    }

    SchedulerBinding.instance.scheduleFrameCallback(tick);
    for (final press in presses) {
      await Future<void>.delayed(
        Duration(milliseconds: (press * 1000).round()) - watch.elapsed,
      );
      _presentor.nextStage();
      stdout.writeln("press at $press");
    }
    await Future<void>.delayed(
      Duration(milliseconds: (seconds * 1000).round()) - watch.elapsed,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    double ms(Duration time) => time.inMicroseconds / 1e3;
    return {
      "renderer": Platform.environment["RENDERER"],
      "load": File("/proc/loadavg").readAsStringSync().trim(),
      "presses": presses,
      "card before": before,
      "card after": _card,
      "memory MB": ProcessInfo.currentRss / 1e6,
      "highest memory MB": ProcessInfo.maxRss / 1e6,
      "pace": "${Pace.shared.step}",
      "ticks": ticks,
      "drawn": drawn,
      "build": [for (final it in timings) ms(it.buildDuration)],
      "raster": [for (final it in timings) ms(it.rasterDuration)],
    };
  }

  /// How long each part of the card has worked for this app, in ms.
  Map<String, Object> get _card {
    final work = <String, Object>{};
    final seen = <String>{};
    for (final entry in Directory("/proc/self/fdinfo").listSync()) {
      try {
        final lines = File(entry.path).readAsLinesSync();
        String? value(String name) => lines
            .where((line) => line.startsWith("$name:"))
            .firstOrNull
            ?.split(":")
            .last
            .trim();
        final client = value("drm-client-id");
        if (client == null || !seen.add(client)) continue;
        work["driver"] = value("drm-driver") ?? "";
        for (final line in lines) {
          final [name, ...rest] = line.split(":");
          if (rest.isEmpty) continue;
          final number = double.tryParse(rest.last.trim().split(" ").first);
          if (number == null) continue;
          if (name.startsWith("drm-engine-")) {
            work[name] = (work[name] as double? ?? 0) + number / 1e6;
          } else if (name == "drm-memory-vram" || name == "drm-total-vram") {
            work["$name MB"] =
                (work["$name MB"] as double? ?? 0) + number / 1024;
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return work;
  }
}
