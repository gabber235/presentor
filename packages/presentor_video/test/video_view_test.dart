import "dart:async";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart" show TakeVideoFrames;
import "package:presentor_video/presentor_video.dart";
import "package:video_player_platform_interface/video_player_platform_interface.dart";

/// A video platform that plays nothing but says what it was asked, and
/// ends a video when the test says so.
class _FakeVideos extends VideoPlayerPlatform {
  final calls = <String>[];
  final _events = <int, StreamController<VideoEvent>>{};
  final sources = <String>[];
  bool fails = false;
  bool hangs = false;
  Size size = const Size(1920, 1080);
  Duration position = Duration.zero;
  Completer<void>? seeking;
  Completer<void>? starting;
  var _next = 0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _next++;
    sources.add(options.dataSource.uri ?? options.dataSource.asset ?? "");
    final events = _events[id] = StreamController<VideoEvent>();
    if (fails) {
      events.addError(PlatformException(code: "broken", message: "broken"));
    } else if (!hangs) {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: 3.seconds,
          size: size,
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    calls.add("dispose");
    await _events.remove(playerId)?.close();
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async =>
      calls.add("looping $looping");

  @override
  Future<void> setVolume(int playerId, double volume) async =>
      calls.add("volume $volume");

  @override
  Future<void> play(int playerId) async {
    calls.add("play");
    await starting?.future;
    _events[playerId]?.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: true,
      ),
    );
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> pause(int playerId) async => calls.add("pause");

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    calls.add("seek ${position.inMilliseconds}");
    await seeking?.future;
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      Text("frame ${options.playerId}");

  /// Plays the video of [playerId] to its end.
  void end(int playerId) =>
      _events[playerId]!.add(VideoEvent(eventType: VideoEventType.completed));
}

/// A platform that has no video player.
class _NoVideos extends VideoPlayerPlatform {}

/// A platform whose player refuses where a clip comes from, as a browser
/// does a file of the computer.
class _RefusesFiles extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async =>
      throw UnsupportedError("no files here");
}

final _clip = VideoClip.file("/movies/party.mov", name: "party");
final _poster = VideoClip.file(
  "/movies/party.mov",
  name: "poster",
  poster: MemoryImage(_pixel),
);

/// A one pixel PNG.
final _pixel = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

extension on WidgetTester {
  Future<Signals> showVideo(
    VideoClip clip, {
    bool live = true,
    bool secret = false,
    bool hidden = false,
    Signals? world,
  }) async {
    final signals = world ?? Signals();
    await pumpWidget(
      PresentationData(
        presentor: Presentor(signals: signals, slides: [_Bare()]),
        signals: signals,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SecretMode(
            hidden: hidden,
            child: LiveMode(
              enabled: live,
              child: VideoView(clip, secret: secret),
            ),
          ),
        ),
      ),
    );
    await pump();
    await pump();
    return signals;
  }

  /// Lets a player that is let go of finish, which the plugin does outside
  /// the test's clock.
  Future<void> letGo() async {
    await runAsync(() => Future<void>.delayed(Duration.zero));
    await settle();
  }

  Future<void> settle() async {
    for (var frame = 0; frame < 5; frame++) {
      await pump(16.ms);
    }
  }
}

class _NoRef extends Fake implements AnimationRef {}

class _Bare extends Slide {
  @override
  String get id => "bare";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}

class _Waiting extends Slide {
  const _Waiting();

  @override
  String get id => "waiting";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("play", (ref) sync* {
      yield _clip.play();
      yield _clip.untilEnded(ref, atMost: 3.seconds);
    });
  }
}

void main() {
  late _FakeVideos videos;
  setUp(() => VideoPlayerPlatform.instance = videos = _FakeVideos());

  testWidgets("only a revealed private film samples protected video", (
    tester,
  ) async {
    final time = Signal.constant(400.ms);
    final clip = VideoClip.asset(
      "photo.mp4",
      package: "album",
      name: "photo",
      syncTo: (signals) => signals.read(time),
    );
    final signals = Signals()..set(clip.playing, true);
    final show = Presentor(signals: signals, slides: [_Bare()]);
    addTearDown(show.dispose);
    final samples = <(String, Duration)>[];
    Future<void> draw({required bool private, required bool locked}) =>
        tester.pumpWidget(
          PresentationData(
            presentor: show,
            signals: signals,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SecretMode(
                hidden: locked,
                child: LiveMode(
                  enabled: false,
                  child: TakeVideoFrames(
                    at: signals.read(time),
                    includeSecrets: private,
                    frame: (asset, position) {
                      samples.add((asset, position));
                      return MemoryImage(_pixel);
                    },
                    child: VideoView(clip, secret: true),
                  ),
                ),
              ),
            ),
          ),
        );
    await draw(private: false, locked: false);
    await draw(private: true, locked: true);
    expect(
      samples,
      isEmpty,
      reason:
          "Neither a public film nor a locked preview may decode this asset",
    );
    await draw(private: true, locked: false);
    signals
      ..set(time, 900.ms)
      ..set(clip.ended, true);
    await draw(private: true, locked: false);
    expect(
      samples,
      [
        ("packages/album/photo.mp4", 400.ms),
        ("packages/album/photo.mp4", 900.ms),
      ],
      reason: "The film must seek on the clip clock and hold its final picture",
    );
    expect(videos.sources, isEmpty, reason: "A film needs no native player");
  });

  for (final seeking in [true, false]) {
    testWidgets(
      "reveal during the initial ${seeking ? "seek" : "play"} restores sound",
      (tester) async {
        final words = Signal.constant(Duration.zero);
        final clip = VideoClip.asset(
          "voice.mp4",
          name: "voice",
          syncTo: (signals) => signals.read(words),
        );
        final signals = await tester.showVideo(
          clip,
          secret: true,
          hidden: true,
        );
        final pending = Completer<void>();
        if (seeking) {
          videos.seeking = pending;
        } else {
          videos.starting = pending;
        }
        signals.set(clip.playing, true);
        await tester.settle();
        expect(
          videos.calls,
          contains(seeking ? "seek 0" : "play"),
          reason: "Startup should still be pending",
        );
        final startup = videos.calls.takeWhile((call) => call != "play");
        expect(
          startup.lastWhere((call) => call.startsWith("volume")),
          "volume 0.0",
          reason: "The player must mute the locked recording before playback",
        );
        await tester.showVideo(clip, secret: true, world: signals);
        pending.complete();
        await tester.settle();
        final volumes = videos.calls.where((call) => call.startsWith("volume"));
        expect(
          volumes.last,
          "volume 1.0",
          reason: "Revealing during startup should restore the current volume",
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets("waits on its first frame until the clip plays", (tester) async {
    final signals = await tester.showVideo(_clip);
    expect(
      find.text("frame 0"),
      findsOneWidget,
      reason: "the video should show once it is open",
    );
    expect(
      videos.sources.single,
      endsWith("/movies/party.mov"),
      reason: "the clip should open its file",
    );
    expect(
      videos.calls,
      isNot(contains("play")),
      reason: "the clip should not play before the script says so",
    );

    signals.set(_clip.playing, true);
    await tester.settle();
    expect(
      videos.calls,
      contains("play"),
      reason: "setting playing should play the video",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a review holds video at the last position the player gave", (
    tester,
  ) async {
    final signals = Signals();
    final show = Presentor(
      signals: signals,
      slides: [_Bare(), const _Waiting()],
    )..jumpTo(const PresentationPosition(1), time: 100.ms);
    addTearDown(show.dispose);
    await tester.pumpWidget(
      PresentationData(
        signals: signals,
        presentor: show,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: VideoView(_clip),
        ),
      ),
    );
    await tester.settle();
    videos.position = 1240.ms;
    await tester.pump(300.ms);
    await tester.settle();
    expect(
      signals.read(_clip.position),
      1240.ms,
      reason: "the visit must keep the actual video position",
    );
    videos.calls.clear();
    show.previousSlide();
    await tester.settle();
    await tester.letGo();
    expect(
      videos.calls,
      contains("dispose"),
      reason: "review releases playback",
    );
    expect(videos.calls, isNot(contains("play")), reason: "review is silent");
    show.returnToLive();
    expect(
      signals.read(_clip.position),
      1240.ms,
      reason: "return must restore the parked position before the next frame",
    );
    await tester.settle();
    expect(
      videos.calls,
      containsAllInOrder(["seek 1240", "play"]),
      reason: "returning must seek before any audio starts",
    );
    await tester.pumpWidget(const SizedBox());
    await tester.letGo();
  });

  testWidgets("tells the script when the clip played to its end", (
    tester,
  ) async {
    final signals = await tester.showVideo(_clip);
    signals.set(_clip.playing, true);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isFalse,
      reason: "a playing clip has not ended",
    );

    videos.end(0);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "the end of the video should set the clip's ended signal",
    );

    videos.calls.clear();
    signals
      ..set(_clip.ended, false)
      ..set(_clip.playing, true);
    await tester.settle();
    expect(
      videos.calls,
      containsAllInOrder(["seek 0", "play"]),
      reason: "playing again should start from the first frame",
    );
    expect(
      signals.read(_clip.ended),
      isFalse,
      reason: "a replay should not end before the video does",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a secret clip plays on behind a blur while hidden", (
    tester,
  ) async {
    final signals = await tester.showVideo(_clip, secret: true, hidden: true);
    bool blurred() => tester.any(find.byKey(const ValueKey("secret_blur")));

    expect(blurred(), isTrue, reason: "a hidden secret clip should be blurred");

    signals.set(_clip.playing, true);
    await tester.settle();
    videos.end(0);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "a blurred clip should still tell the script when it ended",
    );

    await tester.showVideo(_clip, secret: true);
    expect(blurred(), isFalse, reason: "a shown secret clip should be sharp");

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a secret clip is silent while hidden", (tester) async {
    final signals = await tester.showVideo(_clip, secret: true, hidden: true);
    signals.set(_clip.playing, true);
    await tester.settle();
    expect(
      videos.calls
          .takeWhile((call) => call != "play")
          .lastWhere((call) => call.startsWith("volume")),
      "volume 0.0",
      reason: "a hidden secret clip should give nothing away by its sound",
    );

    videos.calls.clear();
    await tester.showVideo(_clip, secret: true);
    expect(
      videos.calls,
      contains("volume 1.0"),
      reason: "revealing the secrets should give the clip its sound",
    );

    videos.calls.clear();
    await tester.showVideo(_clip, secret: true, hidden: true);
    expect(
      videos.calls,
      contains("volume 0.0"),
      reason: "hiding the secrets again should silence the clip",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a reveal catches up with the words before unmuting", (
    tester,
  ) async {
    final words = Signal.constant(Duration.zero);
    final clip = VideoClip.asset(
      "voice.mp4",
      name: "voice",
      syncTo: (signals) => signals.read(words),
    );
    final signals = await tester.showVideo(clip, secret: true, hidden: true);
    signals.set(clip.playing, true);
    await tester.settle();
    videos.position = 800.ms;
    signals.set(words, 1450.ms);
    await tester.pump(150.ms);
    videos.calls.clear();
    final seek = videos.seeking = Completer<void>();
    await tester.showVideo(clip, secret: true, world: signals);
    expect(
      videos.calls,
      ["seek 1450"],
      reason:
          "a late player must stay silent until it reaches the highlighted word",
    );
    seek.complete();
    await tester.settle();
    expect(videos.calls, [
      "seek 1450",
      "volume 1.0",
    ], reason: "a reveal should keep the existing player running");
    await tester.showVideo(clip, secret: true, hidden: true, world: signals);
    videos.calls.clear();
    videos.position = 1985.ms;
    signals.set(words, 2.seconds);
    await tester.showVideo(clip, secret: true, world: signals);
    expect(videos.calls, [
      "volume 1.0",
    ], reason: "a player already in sync should not stumble on a seek");
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a slow seek follows the words and respects a second hide", (
    tester,
  ) async {
    final words = Signal.constant(450.ms);
    final clip = VideoClip.file(
      "/voice.mp4",
      name: "voice",
      syncTo: (signals) => signals.read(words),
    );
    final signals = await tester.showVideo(clip, secret: true, hidden: true);
    signals.set(clip.playing, true);
    await tester.settle();
    expect(
      videos.calls,
      containsAllInOrder(["seek 450", "play"]),
      reason: "a player that opens late should join the words in progress",
    );
    videos.calls.clear();
    final seek = videos.seeking = Completer<void>();
    signals.set(words, 1200.ms);
    await tester.showVideo(clip, secret: true, world: signals);
    signals.set(words, 1350.ms);
    seek.complete();
    await tester.settle();
    expect(videos.calls, [
      "seek 1200",
      "seek 1350",
      "volume 1.0",
    ], reason: "a slow seek should catch up before becoming audible");
    await tester.showVideo(clip, secret: true, hidden: true, world: signals);
    videos.calls.clear();
    final second = videos.seeking = Completer<void>();
    signals.set(words, 1900.ms);
    await tester.showVideo(clip, secret: true, world: signals);
    await tester.showVideo(clip, secret: true, hidden: true, world: signals);
    second.complete();
    await tester.settle();
    expect(videos.calls, [
      "seek 1900",
      "volume 0.0",
    ], reason: "a pending reveal must never restore sound after hiding again");
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a reveal accounts for the time the muted player took to start", (
    tester,
  ) async {
    final words = Signal.constant(Duration.zero);
    final clip = VideoClip.asset(
      "voice.mp4",
      name: "voice",
      syncTo: (signals) => signals.read(words),
    );
    final signals = await tester.showVideo(clip, secret: true, hidden: true);
    signals.set(clip.playing, true);
    await tester.settle();
    videos.position = 85.ms;
    signals.set(words, 200.ms);
    await tester.pump(150.ms);
    videos.position = 810.ms;
    signals.set(words, 1600.ms);
    await tester.pump(150.ms);
    videos.calls.clear();
    await tester.showVideo(clip, secret: true, world: signals);
    expect(
      videos.calls,
      ["seek 1715", "volume 1.0"],
      reason:
          "a seek should allow for the measured 115 ms startup, even after a later stall",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("stopping freezes the clip on its first frame", (tester) async {
    final signals = await tester.showVideo(_clip);
    signals.set(_clip.playing, true);
    await tester.settle();
    videos.calls.clear();

    signals.set(_clip.playing, false);
    await tester.settle();
    expect(
      videos.calls,
      containsAllInOrder(["pause", "seek 0"]),
      reason: "a stopped clip should go back to its first frame",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a looping clip is set to loop and never ends", (tester) async {
    final loop = VideoClip.file("/movies/loop.mov", name: "loop", loop: true);
    final signals = await tester.showVideo(loop);
    signals.set(loop.playing, true);
    await tester.settle();
    expect(
      videos.calls,
      contains("looping true"),
      reason: "the player should loop the clip",
    );
    expect(
      signals.read(loop.ended),
      isFalse,
      reason: "a looping clip should not end",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a clip that cannot play ends at once, so the show goes on", (
    tester,
  ) async {
    videos.fails = true;
    final signals = await tester.showVideo(_clip);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "a script waiting for a broken clip should not wait",
    );
    expect(
      find.text("party could not play"),
      findsOneWidget,
      reason: "a broken clip should say so in its stand-in",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a missing video decoder cannot leave audio playing alone", (
    tester,
  ) async {
    videos.size = Size.zero;
    final clip = VideoClip.file("mixed.mp4", name: "mixed", loop: true);
    final signals = await tester.showVideo(clip);
    signals.set(clip.playing, true);
    await tester.settle();
    expect(
      signals.read(clip.ended),
      isTrue,
      reason: "a clip without a picture should fail even when audio opens",
    );
    expect(
      videos.calls,
      isNot(contains("play")),
      reason: "the audience should never hear a clip without its picture",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a video that never opens ends its clip in bounded time", (
    tester,
  ) async {
    videos.hangs = true;
    final signals = await tester.showVideo(_clip);
    signals.set(_clip.playing, true);
    await tester.pump(9.seconds);
    expect(
      signals.read(_clip.ended),
      isFalse,
      reason: "a slow video should get time to open",
    );
    await tester.pump(1.seconds);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "a script should not wait for a video that never opens",
    );
    expect(
      find.text("party could not play"),
      findsOneWidget,
      reason: "the clip should show its stand-in",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a video that stands still ends its clip and is let go of", (
    tester,
  ) async {
    final signals = await tester.showVideo(_clip);
    signals.set(_clip.playing, true);
    await tester.settle();
    for (var second = 1; second <= 8; second++) {
      videos.position = Duration(milliseconds: 100 * second);
      await tester.pump(1.seconds);
    }
    expect(
      signals.read(_clip.ended),
      isFalse,
      reason: "a video that moves on should keep playing",
    );
    for (var second = 0; second < 7; second++) {
      await tester.pump(1.seconds);
    }
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "a stalled video should not hold up the script",
    );
    await tester.letGo();
    expect(
      videos.calls,
      contains("dispose"),
      reason: "a stalled video should let go of its decoder",
    );
    await tester.pumpWidget(const SizedBox());
    await tester.letGo();
    expect(
      videos.calls.where((call) => call == "dispose"),
      hasLength(1),
      reason: "the player should be let go of once",
    );
  });

  testWidgets("a clip stopped while it seeks never sounds", (tester) async {
    final signals = await tester.showVideo(_clip);
    final seeking = videos.seeking = Completer<void>();
    signals.set(_clip.playing, true);
    await tester.settle();
    signals.set(_clip.playing, false);
    await tester.settle();
    seeking.complete();
    await tester.settle();
    expect(
      videos.calls,
      isNot(contains("play")),
      reason: "a play that was taken back should not start late",
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a clip that leaves the slide while it seeks never sounds", (
    tester,
  ) async {
    final signals = await tester.showVideo(_clip);
    final seeking = videos.seeking = Completer<void>();
    signals.set(_clip.playing, true);
    await tester.settle();
    await tester.pumpWidget(const SizedBox());
    seeking.complete();
    await tester.letGo();
    expect(
      videos.calls,
      isNot(contains("play")),
      reason: "a video that is gone should not start",
    );
    expect(
      videos.calls,
      contains("dispose"),
      reason: "a video that is gone should let go of its decoder",
    );
  });

  testWidgets("a broken clip ends at once each time it is played", (
    tester,
  ) async {
    videos.fails = true;
    final signals = await tester.showVideo(_clip);
    await tester.settle();
    signals
      ..set(_clip.ended, false)
      ..set(_clip.playing, true);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "the script that plays a broken clip should not wait for it",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a clip that was waited out does not play again on return", (
    tester,
  ) async {
    final deck = Playthrough.shared([const _Waiting(), _Bare()]);
    expect(
      Signals()..patchAll(deck.worldAt(1)),
      isA<Signals>().having(
        (world) => world.read(_clip.ended),
        "ended",
        isTrue,
      ),
      reason: "coming back to the slide should not start the clip's sound",
    );
  });

  testWidgets("a jump past a clip that is on screen does not play it", (
    tester,
  ) async {
    final signals = await tester.showVideo(_clip);
    signals
      ..set(_clip.playing, true)
      ..set(_clip.ended, true);
    await tester.settle();
    expect(
      videos.calls,
      isNot(contains("play")),
      reason: "the clip started and ended within the jump, so it stays silent",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a Linux app without GStreamer never starts a player", (
    tester,
  ) async {
    const channel = MethodChannel("presentor/video");
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: "missing_gstreamer");
    });
    final signals = await tester.showVideo(_poster);
    await tester.settle();
    expect(
      videos.sources,
      isEmpty,
      reason:
          "a player that cannot be created would keep its lifecycle observer",
    );
    expect(
      find.image(_poster.poster!),
      findsOneWidget,
      reason: "the poster must stay visible when the library is absent",
    );
    expect(
      signals.read(_poster.ended),
      isTrue,
      reason: "a missing runtime must release the script immediately",
    );
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets("a clip ends at once on a platform without a video player", (
    tester,
  ) async {
    VideoPlayerPlatform.instance = _NoVideos();
    final signals = await tester.showVideo(_clip);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "a script should not wait where no video can play",
    );
    expect(
      find.text("party could not play"),
      findsOneWidget,
      reason: "the clip should say so in its stand-in",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a clip ends at once where files cannot be opened", (
    tester,
  ) async {
    VideoPlayerPlatform.instance = _RefusesFiles();
    final signals = await tester.showVideo(_clip);
    await tester.settle();
    expect(
      signals.read(_clip.ended),
      isTrue,
      reason: "a script should not wait for a video that never opens",
    );
    expect(
      find.text("party could not play"),
      findsOneWidget,
      reason: "the clip should say so in its stand-in",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("the poster stays under a video that has no frame yet", (
    tester,
  ) async {
    await tester.showVideo(_poster);
    expect(
      find.text("frame 0"),
      findsOneWidget,
      reason: "the video should be open",
    );
    expect(
      find.image(_poster.poster!),
      findsOneWidget,
      reason: "an open video can still be blank, so its poster should show",
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a still shows the poster and opens no video", (tester) async {
    await tester.showVideo(_poster, live: false);
    expect(
      find.byType(Image),
      findsOneWidget,
      reason: "a still should show the poster",
    );
    expect(
      videos.sources,
      isEmpty,
      reason: "a still should not open the video",
    );

    await tester.showVideo(_clip, live: false);
    expect(
      find.text("Video"),
      findsOneWidget,
      reason: "a still without a poster should show the plain stand-in",
    );
  });

  group("a clip with a length", () {
    final clip = VideoClip.asset("photo.mp4", name: "photo", length: 2.seconds);
    late Signals signals;
    late void Function(Duration) tick;

    void run(Iterable<Script> Function(AnimationRef ref) script) {
      final presentor = Presentor(signals: signals, slides: [_Bare()]);
      addTearDown(presentor.dispose);
      final animator = Animator(script);
      final ref = AnimationRef(
        scope: "",
        presentor: presentor,
        signals: signals,
        animator: animator,
      );
      tick = (time) => animator.tick(ref, time);
      tick(Duration.zero);
    }

    setUp(() => signals = Signals());

    test("tells its own time from play on, and none after stop", () {
      run(
        (ref) => [
          clip.play(),
          wait(500.ms),
          clip.stop(),
          wait(500.ms),
          clip.play(),
          wait(5.seconds),
        ],
      );
      tick(400.ms);
      expect(
        clip.timeIn(signals),
        equals(400.ms),
        reason: "the clip should know where it is without any wiring",
      );
      tick(300.ms);
      expect(
        clip.timeIn(signals),
        equals(Duration.zero),
        reason: "a stopped clip is on its first frame",
      );
      tick(800.ms);
      expect(
        clip.timeIn(signals),
        equals(500.ms),
        reason: "playing again should start its time again",
      );
      tick(5.seconds);
      expect(
        clip.timeIn(signals),
        equals(2.seconds),
        reason: "the time should stop at the end of the clip",
      );
    });

    test("waits for its end no longer than its length asks", () {
      run((ref) => [clip.play(), clip.untilEnded(ref)]);
      tick(2.seconds);
      expect(
        signals.read(clip.ended),
        isFalse,
        reason: "a player that started late should get to its end",
      );
      tick(1.seconds);
      expect(
        signals.read(clip.ended),
        isTrue,
        reason: "a clip that never tells its end should not hold up the show",
      );
      expect(
        () => _clip.untilEnded(_NoRef()),
        throwsArgumentError,
        reason: "without a length the author has to say how long to wait",
      );
    });

    testWidgets("shows its frames in a film", (tester) async {
      run((ref) => [clip.play(), wait(5.seconds)]);
      final samples = <Duration>[];
      final presentor = Presentor(signals: signals, slides: [_Bare()]);
      addTearDown(presentor.dispose);
      for (final step in [400.ms, 600.ms]) {
        tick(step);
        await tester.pumpWidget(
          PresentationData(
            presentor: presentor,
            signals: signals,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: LiveMode(
                enabled: false,
                child: TakeVideoFrames(
                  at: step,
                  includeSecrets: false,
                  frame: (asset, position) {
                    samples.add(position);
                    return MemoryImage(_pixel);
                  },
                  child: VideoView(clip, key: ValueKey(step)),
                ),
              ),
            ),
          ),
        );
      }
      expect(
        samples,
        equals([400.ms, 1.seconds]),
        reason: "the film should follow the clip, not its poster",
      );
    });

    testWidgets("goes on where it would be when a player comes later", (
      tester,
    ) async {
      run((ref) => [clip.play(), wait(5.seconds)]);
      tick(700.ms);
      await tester.showVideo(clip, world: signals);
      await tester.settle();
      expect(
        videos.calls,
        containsAllInOrder(["seek 700", "play"]),
        reason: "the picture should be the one the story is at",
      );
      await tester.pumpWidget(const SizedBox());
      await tester.letGo();
    });

    testWidgets("rests on its last frame when it had played out", (
      tester,
    ) async {
      run((ref) => [clip.play(), wait(5.seconds)]);
      tick(4.seconds);
      await tester.showVideo(clip, world: signals);
      await tester.settle();
      expect(
        videos.calls,
        allOf(contains("seek 2000"), isNot(contains("play"))),
        reason: "going back to a slide should not sound its clip again",
      );
      expect(
        signals.read(clip.ended),
        isTrue,
        reason: "a script that waits for the end should go on",
      );
      await tester.pumpWidget(const SizedBox());
      await tester.letGo();
    });
  });

  test("play and stop set the clip's signals, and untilEnded waits for "
      "the end", () {
    final signals = Signals();
    final presentor = Presentor(signals: signals, slides: [_Bare()]);
    final animator = Animator((ref) sync* {
      yield _clip.play();
      yield _clip.untilEnded(ref, atMost: 3.seconds);
      yield _clip.stop();
    });
    final ref = AnimationRef(
      scope: "",
      presentor: presentor,
      signals: signals,
      animator: animator,
    );

    animator.tick(ref, Duration.zero);
    expect(
      signals.read(_clip.playing),
      isTrue,
      reason: "play should set the clip playing",
    );

    animator.tick(ref, 1.seconds);
    signals.set(_clip.ended, true);
    animator.tick(ref, 16.ms);
    expect(
      signals.read(_clip.playing),
      isFalse,
      reason: "the wait should end when the clip ended, before its atMost",
    );
  });
}
