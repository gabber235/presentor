import "dart:ui" show PointerDeviceKind;

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session_io.dart";
import "package:presentor_launcher/src/studio_live_none.dart" as none;

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  testWidgets(
    "studio panels reopen at the chosen size with the same selection",
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final studio = await tester.openStudio(talk);
      studio.select(const SelectedClip("tick"));
      await tester.pump();
      final inspector = find.byKey(const ValueKey("studio_inspector"));
      final ruler = find.byKey(const ValueKey("studio_ruler"));
      final grip = find.byKey(const ValueKey("resize_inspector"));
      final width = tester.getSize(inspector).width;
      final y = tester.getTopLeft(ruler).dy;
      await tester.drag(grip, const Offset(-60, 0));
      await tester.pump();
      await tester.drag(
        find.byKey(const ValueKey("resize_timeline")),
        const Offset(0, -70),
      );
      await tester.pump();
      for (final panel in ["inspector", "timeline"]) {
        await tester.tap(find.byTooltip("Hide $panel"));
        await tester.pump();
      }
      expect(
        inspector,
        findsNothing,
        reason: "the collapsed inspector should be hidden",
      );
      expect(
        ruler,
        findsNothing,
        reason: "the collapsed timeline should be hidden",
      );
      for (final panel in ["timeline", "inspector"]) {
        await tester.tap(find.byTooltip("Show $panel"));
        await tester.pump();
      }
      expect(
        tester.getSize(inspector).width,
        closeTo(width + 60, 1),
        reason: "reopening the inspector should keep its new width",
      );
      expect(
        tester.getTopLeft(ruler).dy,
        closeTo(y - 70, 1),
        reason: "reopening the timeline should keep its new height",
      );
      expect(
        find.byKey(const ValueKey("inspector_offset")),
        findsOneWidget,
        reason: "the same clip should still be selected",
      );
      await tester.tap(grip);
      await tester.pump(80.ms);
      await tester.tap(grip);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(inspector).width,
        width,
        reason: "a double click should restore the default width",
      );
    },
  );

  testWidgets("the record shortcut stays visible in a narrow studio", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = await tester.openStudio(talk);
    controller.select(const SelectedStage(orbitStage));
    await tester.pump();
    final record = tester.getRect(find.text("record"));
    final studio = tester.getRect(find.byKey(const ValueKey("studio")));
    expect(
      studio.contains(record.bottomRight),
      isTrue,
      reason: "the last shortcut should fit inside the studio after wrapping",
    );
  });

  testWidgets("S opens and closes studio mode", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await tester.openStudio(talk);

    expect(
      find.byKey(const ValueKey("studio")),
      findsOneWidget,
      reason: "S should open the studio over the presentation",
    );
    studio.seek(studio.timeline.stageOf(0, 1)!.start + 10.ms);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();

    expect(
      find.byKey(const ValueKey("studio")),
      findsNothing,
      reason: "S again should close the studio",
    );
    final presentor = tester
        .widget<PresentationData>(find.byType(PresentationData))
        .presentor;
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "the presentation should go on from the stage at the playhead",
    );
  });

  testWidgets("without a session S opens nothing and nothing writes", (
    tester,
  ) async {
    await tester.pumpWidget(
      TalkApp(
        deck: launchDeck,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(talk.layer),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();

    expect(
      find.byType(StudioScreen),
      findsNothing,
      reason: "a built app has no studio session, so no studio opens",
    );
    expect(
      none.followStudios({"launch": talk.db}),
      isEmpty,
      reason:
          "the web follows no file, so it never opens a session that writes",
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final phone = studioSessionOf(() => talk.files.writerOf("launch"));
    debugDefaultTargetPlatformOverride = null;
    expect(
      phone,
      isNull,
      reason: "only a desktop run from a talks folder writes the studio",
    );
  });

  Future<StudioController> openWide(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.openStudio(talk);
  }

  for (final (place, spot) in [
    ("the timeline", find.byKey(const ValueKey("studio_ruler"))),
    ("the slide", find.text("launch")),
  ]) {
    testWidgets("Space plays after a click from the search to $place", (
      tester,
    ) async {
      final studio = await openWide(tester);
      await tester.tap(
        find.byKey(const ValueKey("browser:search")),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await tester.tapAt(
        tester.getCenter(spot.first),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(400.ms);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(
        studio.playing,
        isTrue,
        reason: "leaving the search should give the keys back to the studio",
      );
      studio.togglePlay();
      await tester.pump();
    });
  }

  testWidgets("a click on the timeline takes the keys from the sound list", (
    tester,
  ) async {
    final studio = await openWide(tester);
    await tester.tap(find.byKey(ValueKey("browser:sound:${talk.tick.hash}")));
    await tester.pump(400.ms);
    await tester.tap(find.byKey(const ValueKey("studio_ruler")));
    await tester.pump(400.ms);
    studio.seek(100.ms, sound: false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(
      studio.range,
      isNotNull,
      reason: "I should mark the timeline that was clicked, not the sound",
    );
  });

  for (final (from, spot) in [
    ("the search", "browser:search"),
    ("the sound list", "browser:sound:"),
  ]) {
    for (final clicks in [true, false]) {
      if (!clicks && from == "the search") continue;
      testWidgets("Escape leaves the waveform from $from, clicked: $clicks", (
        tester,
      ) async {
        final studio = await openWide(tester);
        studio
          ..select(const SelectedClip("Launch/intro"))
          ..openWaveform();
        await tester.pumpAndSettle();
        final key = spot.endsWith(":") ? "$spot${talk.tick.hash}" : spot;
        await tester.tap(
          find.byKey(ValueKey(key)),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump(400.ms);
        if (clicks) {
          await tester.tap(
            find.byKey(const ValueKey("source_view")),
            kind: PointerDeviceKind.mouse,
          );
          await tester.pump(400.ms);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          studio.waveform,
          isNull,
          reason: "one Escape should go back to the timeline",
        );
      });
    }
  }

  testWidgets("an export gets a talk that is played to its end", (
    tester,
  ) async {
    final studio = await tester.openStudio(talk, deck: longDeck);
    await tester.pumpAndSettle();
    final stage = studio.timeline.stages.first;
    studio.setHold(stage.key, stage.length + 1.seconds);
    final flushed = studio.flush();
    expect(
      studio.play.steps(0).first.hold,
      stage.length + 1.seconds,
      reason: "waiting for the edits should finish the play of them",
    );
    await tester.pumpAndSettle();
    await flushed;
  });

  testWidgets("the studio uses a dark canvas and launcher typography", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.openStudio(talk);

    final background = tester.widget<ColoredBox>(
      find.byKey(const ValueKey("studio")),
    );
    expect(
      background.color,
      const Color(0xFF101217),
      reason: "the canvas should recede behind the preview and controls",
    );
    final title = tester.widget<Text>(find.text("Launch").first);
    expect(
      title.style?.fontFamily,
      ibmPlexSansFamily,
      reason: "the studio's text is the chrome's typeface",
    );
    expect(
      find.byType(ChromeKeyHint),
      findsWidgets,
      reason: "the key hints are the chrome's key caps",
    );
    final playhead = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byKey(const ValueKey("studio_playhead")),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(
      playhead.color,
      ChromeColors.ink,
      reason: "the playhead is the chrome's red",
    );
  });
}
