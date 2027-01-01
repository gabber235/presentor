import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_launcher/src/studio/studio_export.dart";
import "package:presentor_launcher/src/studio/studio_export_io.dart";

void main() {
  group("StudioExportRequest and validation", () {
    test("cliArguments match presentor deck film parser", () {
      for (final theme in StudioExportTheme.values) {
        for (final fps in studioExportFrameRates) {
          for (final ext in [".mp4", ".mkv"]) {
            final request = StudioExportRequest(
              talkId: "intro",
              workspacePath: "/tmp/talks",
              outputPath: "/tmp/out/intro$ext",
              fps: fps,
              theme: theme,
            );
            expect(
              request.cliArguments.first,
              "deck",
              reason: "the CLI command must start with the deck subcommand",
            );
            final parsed = DeckRequest.parse(
              request.cliArguments.skip(1).toList(),
            );
            expect(
              parsed.command,
              DeckCommand.film,
              reason: "the subcommand must parse as DeckCommand.film",
            );
            expect(
              parsed.deck,
              "intro",
              reason: "the talk id must parse as the deck target",
            );
            expect(parsed.themes, [
              theme.cliValue,
            ], reason: "the chosen theme must parse cleanly");
            expect(
              parsed.fps,
              fps,
              reason: "every offered frame rate must be accepted by deck film",
            );
            expect(
              parsed.output,
              "/tmp/out/intro$ext",
              reason: "the output path must be forwarded verbatim",
            );
            expect(
              parsed.json,
              isTrue,
              reason: "the CLI should emit structured JSON on stdout",
            );
          }
        }
      }
    });

    test("cliArguments encode audio lanes and range for DeckRequest.parse", () {
      final subset = StudioExportRequest(
        talkId: "intro",
        workspacePath: "/tmp/talks",
        outputPath: "/tmp/out/clip.mp4",
        audioLanes: const {StudioAudioLane.voice, StudioAudioLane.music},
        range: (start: 250.ms, end: 1250.ms),
      );
      final parsedSubset = DeckRequest.parse(
        subset.cliArguments.skip(1).toList(),
      );
      expect(parsedSubset.audio, {
        "voice",
        "music",
      }, reason: "selected audio lanes must parse into DeckRequest.audio");
      expect(parsedSubset.range, (
        start: 250.ms,
        end: 1250.ms,
      ), reason: "selected range must parse into DeckRequest.range");

      final frame = subset.copyWith(
        range: () => (start: Duration.zero, end: 1.frames),
      );
      expect(
        DeckRequest.parse(frame.cliArguments.skip(1).toList()).range,
        frame.range,
        reason:
            "A frame at 60 fps must survive the round trip through CLI arguments",
      );

      final muted = subset.copyWith(
        audioLanes: const <StudioAudioLane>{},
        range: () => null,
      );
      final parsedMuted = DeckRequest.parse(
        muted.cliArguments.skip(1).toList(),
      );
      expect(
        parsedMuted.audio,
        isEmpty,
        reason: "empty audio lane selection must pass --audio none",
      );
      expect(
        parsedMuted.range,
        isNull,
        reason: "clearing range must omit --range",
      );
    });

    test("validates output path, extension, directories, and fps", () {
      expect(
        validateStudioExportInput(outputPath: "", fps: 60),
        isNotNull,
        reason: "an empty output path must be rejected",
      );
      expect(
        validateStudioExportInput(outputPath: "/tmp/out", fps: 60),
        contains(".mp4"),
        reason: "a path without .mp4 or .mkv must be rejected",
      );
      expect(
        validateStudioExportInput(
          outputPath: "/tmp/out.mp4",
          fps: 60,
          isExistingDirectory: true,
        ),
        contains("folder"),
        reason: "an existing directory must be rejected as an output file",
      );
      expect(
        validateStudioExportInput(outputPath: "/tmp/out.mp4", fps: 24),
        contains("divide 60"),
        reason: "frame rates that do not divide 60 must be rejected",
      );
      expect(
        validateStudioExportInput(outputPath: "/tmp/out.mkv", fps: 30),
        isNull,
        reason: "valid .mkv paths and 60-divisor frame rates must pass",
      );
    });

    test("nextAvailableExportPath picks the next free numbered sibling", () {
      final taken = {"/out/talk.mp4", "/out/talk-2.mp4"};
      expect(
        nextAvailableExportPath("/out/talk.mp4", exists: taken.contains),
        "/out/talk-3.mp4",
        reason: "should skip already taken numbered suffixes",
      );
      expect(
        nextAvailableExportPath("/out/talk-2.mp4", exists: taken.contains),
        "/out/talk-3.mp4",
        reason: "should increment an existing trailing number cleanly",
      );
    });

    test("withStudioExportFormat switches between mp4 and mkv", () {
      expect(
        withStudioExportFormat("/out/talk.mp4", StudioExportFormat.mkv),
        "/out/talk.mkv",
        reason: "switching to MKV replaces the .mp4 suffix",
      );
      expect(
        withStudioExportFormat("/out/talk.MKV", StudioExportFormat.mp4),
        "/out/talk.mp4",
        reason: "switching to MP4 replaces uppercase .MKV case-insensitively",
      );
    });

    test("parseStudioExportReport reads what the renderer wrote", () {
      const report = """
{"film":"/tmp/intro.mp4","theme":"dark","fps":30,"frames":90,"seconds":3.0,"audio":{"events":[{},{}],"cut":[{"clip":"bgm","key":"Intro/one","cutMs":250,"where":"end"}]}}
""";
      final result = parseStudioExportReport(
        report,
        fallbackOutputPath: "/fallback.mp4",
        fallbackFps: 60,
        fallbackTheme: StudioExportTheme.light,
      );
      expect(
        result.outputPath,
        "/tmp/intro.mp4",
        reason: "should read the reported output path from JSON",
      );
      expect(
        result.theme,
        StudioExportTheme.dark,
        reason: "should read the reported theme from JSON",
      );
      expect(
        result.fps,
        30,
        reason: "should read the reported frame rate from JSON",
      );
      expect(
        result.frames,
        90,
        reason: "should read the rendered frame count from JSON",
      );
      expect(
        result.audioClipCount,
        2,
        reason: "should count mixed audio clips from JSON",
      );
      expect(
        result.audioCuts.length,
        1,
        reason: "should preserve reported audio cut warnings",
      );
    });
  });

  test("the time left follows how fast the frames are drawn lately", () {
    final pace = StudioExportPace();
    expect(
      [pace.leftAt(100.seconds, 0, 6000), pace.leftAt(102.seconds, 40, 6000)],
      [null, null],
      reason: "two seconds of drawing are too few to say anything",
    );
    expect(
      pace.leftAt(110.seconds, 200, 6000),
      290.seconds,
      reason:
          "20 frames a second leave 5800 frames for 290 seconds, however "
          "long the compiling before it took",
    );
    for (var second = 111; second <= 200; second++) {
      pace.leftAt(second.seconds, 200 + (second - 110) * 10, 6000);
    }
    expect(
      pace.leftAt(201.seconds, 1110, 6000),
      489.seconds,
      reason: "a computer that got slower should raise what is left",
    );
    expect(
      [
        30.seconds,
        90.seconds,
        35.minutes,
        60.minutes,
        95.minutes,
      ].map(formatExportLeft),
      [
        "Less than a minute left",
        "About 2 min left",
        "About 35 min left",
        "About 1 h left",
        "About 1 h 35 min left",
      ],
      reason: "an estimate should not look more exact than it is",
    );
  });
}
