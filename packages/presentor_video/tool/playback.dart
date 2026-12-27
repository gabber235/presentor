import "dart:async";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/presentor_video.dart";
import "package:video_player/video_player.dart";

/// A live deck for the desktop video check. The host captures the window
/// while both players are moving and keeps the log if a check fails.
final playback = Deck(title: "Playback", slides: [_Movies()]);

final _folder =
    Platform.environment["VIDEO_POSTER"] ??
    Platform.environment["VIDEO_CHECK"]!;
final _file = File("$_folder/clip.mp4");
final _posterOnly = Platform.environment.containsKey("VIDEO_POSTER");
final _poster = VideoClip.file(
  _file.path,
  name: "test pattern",
  poster: FileImage(File("$_folder/poster.png")),
);
final _broken = VideoClip.file("$_folder/broken.mp4", name: "broken");

class _Movies extends Slide {
  @override
  String get id => "movies";

  @override
  Widget build(BuildContext context) =>
      LiveMode.of(context) ? const _Players() : const SizedBox.expand();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("open", (ref) sync* {});
  }
}

class _Players extends StatefulWidget {
  const _Players();

  @override
  State<_Players> createState() => _PlayersState();
}

class _PlayersState extends State<_Players> {
  final _first = VideoPlayerController.file(_file);
  final _second = VideoPlayerController.asset("clip.mp4");

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  Future<void> _until(String what, bool Function() ready) async {
    final elapsed = Stopwatch()..start();
    while (!ready()) {
      if (elapsed.elapsed > 10.seconds) {
        throw StateError("Timed out waiting for $what");
      }
      await Future<void>.delayed(30.ms);
    }
    debugPrint("Passed $what");
  }

  Future<void> _check() async {
    try {
      final signals = Presentation.signalsOf(context);
      if (_posterOnly) {
        await _until("poster", () => signals.read(_poster.ended));
        return;
      }
      final opening = VideoPlayerController.file(_file);
      unawaited(opening.initialize().catchError((Object _) {}));
      await opening.dispose();
      await Future.wait([
        _first.initialize(),
        _second.initialize(),
      ]).timeout(10.seconds);
      for (final player in [_first, _second]) {
        final value = player.value;
        if (value.size != const Size(480, 270) ||
            value.duration < 2900.ms ||
            value.isPlaying ||
            value.position != Duration.zero) {
          throw StateError("Invalid first frame $value");
        }
      }
      await _until("broken clip", () => signals.read(_broken.ended));
      await _second.setVolume(0);
      await _first.setLooping(true);
      await _first.play();
      await _second.play();
      await _until(
        "two clips playing",
        () => _first.value.position > 300.ms && _second.value.position > 300.ms,
      );
      File("$_folder/playing").writeAsStringSync("playing");
      await _until("first loop", () => _first.value.position > 2500.ms);
      await _until("loop restarted", () => _first.value.position < 1500.ms);
      await _until("second clip ended", () => _second.value.isCompleted);
      await _until("screenshot", File("$_folder/picture.png").existsSync);
      await _first.pause();
      await _first.seekTo(1900.ms);
      await Future<void>.delayed(350.ms);
      final actual = await _first.position;
      if (_first.value.isPlaying ||
          actual == null ||
          (actual - 1900.ms).abs() > 200.ms) {
        throw StateError("Paused at $actual instead of 1.9s");
      }
      await _first.play();
      await _until("resume", () => _first.value.position > 2200.ms);
      await _first.dispose();
      await _second.dispose();
      File("$_folder/passed").writeAsStringSync("passed");
    } on Object catch (error, trace) {
      File("$_folder/failed").writeAsStringSync("$error\n$trace");
    }
  }

  @override
  Widget build(BuildContext context) => _posterOnly
      ? VideoView(_poster)
      : Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  for (final player in [_first, _second])
                    Expanded(child: VideoPlayer(player)),
                ],
              ),
            ),
            SizedBox(height: 60, child: VideoView(_broken)),
          ],
        );
}
