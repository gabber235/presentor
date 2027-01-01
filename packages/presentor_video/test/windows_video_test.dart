import "dart:async";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_video/src/windows_video.dart";
import "package:video_player_platform_interface/video_player_platform_interface.dart";

void main() {
  const channel = MethodChannel("presentor/video");
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final asset = VideoCreationOptions(
    dataSource: DataSource(
      sourceType: DataSourceType.asset,
      asset: "clips/a b.mp4",
      package: "example",
    ),
    viewType: VideoViewType.textureView,
  );

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test("a hot restart stops looping clips from the old isolate", () async {
    final active = <int>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case "open":
          active.add(7);
          return 7;
        case "init":
          active.clear();
        case "dispose":
          active.remove((call.arguments as List).first);
      }
      return null;
    });
    final previous = WindowsVideo();
    final id = await previous.createWithOptions(asset);
    final events = previous.videoEventsFor(id).listen((_) {});
    await Future<void>.delayed(Duration.zero);
    await previous.setLooping(id, true);
    await previous.play(id);
    expect(active, {7}, reason: "a player must be running before the restart");
    await WindowsVideo().init();
    final remaining = active.toSet();
    await events.cancel();
    await previous.dispose(id);
    expect(
      remaining,
      isEmpty,
      reason: "the new isolate must silence old players without their ids",
    );
  });

  testWidgets("closing while Windows opens releases a late texture", (
    tester,
  ) async {
    final opening = Completer<int>();
    final disposed = <int>[];
    String? uri;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as List;
      switch (call.method) {
        case "open":
          uri = args.last as String;
          return opening.future;
        case "dispose":
          disposed.add(args.first as int);
          return null;
        default:
          fail("A closed clip cannot ask for another frame.");
      }
    });
    final windows = WindowsVideo();
    final id = await windows.createWithOptions(asset);
    final events = windows.videoEventsFor(id).toList();
    await tester.pump();
    await windows.dispose(id);
    opening.complete(23);
    await tester.pump(100.ms);
    expect(
      uri,
      endsWith("/data/flutter_assets/packages/example/clips/a%20b.mp4"),
      reason: "a packaged asset opens at its escaped path in this app",
    );
    expect(
      await events,
      isEmpty,
      reason: "the departed slide receives no events",
    );
    expect(disposed, [23], reason: "the late texture is released exactly once");
  });

  test("a Windows decoder error reaches a player only once", () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == "open") return 7;
      if (call.method == "dispose") return null;
      throw PlatformException(code: "cannot_play", message: "Invalid video");
    });
    final windows = WindowsVideo();
    final id = await windows.createWithOptions(asset);
    final errors = <Object>[];
    final failed = Completer<void>();
    final events = windows
        .videoEventsFor(id)
        .listen(
          (_) => fail("A broken file must never announce a first frame."),
          onError: (Object error) {
            errors.add(error);
            if (!failed.isCompleted) failed.complete();
          },
        );
    await failed.future.timeout(2.seconds);
    await windows.play(id);
    await events.cancel();
    await windows.dispose(id);
    expect(
      errors,
      [isA<PlatformException>()],
      reason:
          "a controller receives a single playback failure even if play races it",
    );
  });
}
