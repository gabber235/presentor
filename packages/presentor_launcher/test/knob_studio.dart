import "dart:io";

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_fakes.dart";

/// A talks folder with one studio file, for a test of the controls of a talk.
class TalkFolder {
  TalkFolder() {
    StudioStore.create(db).close();
  }

  final path = Directory.systemTemp.createTempSync("studio_controls").path;
  late final files = StudioFiles(
    {"talk": db},
    library: "$path/sounds/${SoundLibrary.file}",
    background: false,
    every: null,
  );

  String get db => "$path/studio.db";

  StudioLayer read() => StudioStore.read(db, (store) => store.layer);

  Object? saved(String name) =>
      read().settings.valueOf<Object>(StudioSetting.knob, name);

  void save(String name, Object value) => StudioStore.open(db)
    ..apply(StudioChange([RowEdit.cell(StudioSetting.knob.on(name), value)]))
    ..close();

  /// Has a sound of two seconds start with the first stage.
  void sounds() => StudioStore.open(db)
    ..apply(
      StudioChange([
        RowEdit.clip(
          "tick",
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            key: "One/start",
            sound: TalkSound(
              StudioSound(
                hash: "a" * 64,
                name: "tick",
                format: "wav",
                length: 2.seconds,
              ),
            ),
          ),
        ),
      ]),
    )
    ..close();

  /// Sees what another process wrote.
  void follow() => files.look();

  void delete() {
    files.dispose();
    Directory(path).deleteSync(recursive: true);
  }
}

/// Opens the settings of a deck in Studio.
extension OpenControls on WidgetTester {
  Future<StudioController> openControls(
    TalkFolder folder,
    List<Slide> slides, {
    List<StudioControl> talk = const [],
    Size size = const Size(1400, 1000),
    Size canvas = const Size(320, 180),
    RecordingStudioAudio? audio,
    bool exports = false,
  }) async {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      TalkApp(
        deck: Deck(
          title: "Controls",
          slides: slides,
          designSize: canvas,
          controls: talk,
        ),
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(
          folder.files.followed["talk"]!.live,
          openSession: () => StudioSession(
            file: folder.files.writerOf("talk"),
            audio: audio ?? RecordingStudioAudio(),
            recorder: const SilentRecorder(),
            talkId: exports ? "talk" : null,
            workspacePath: exports ? folder.path : null,
          ),
        ),
      ),
    );
    await pump();
    await sendKeyEvent(LogicalKeyboardKey.keyS);
    await pumpAndSettle();
    final studio = widget<StudioScreen>(find.byType(StudioScreen)).controller
      ..seek(900.ms, sound: false);
    await pumpAndSettle();
    return studio;
  }

  double get slideScale => getSize(find.byType(KnobHandles)).width == 0
      ? 0
      : renderObject<RenderBox>(
          find.byType(KnobHandles),
        ).getTransformTo(null).getMaxScaleOnAxis();
}

/// The line of the control called [label] in the settings.
Finder lineOf(String label) => find.byWidgetPredicate(
  (widget) => widget is KnobControl && widget.edit.label == label,
  description: "the line of $label",
);

/// [found] in the line of the control called [label].
Finder inLine(String label, Finder found) =>
    find.descendant(of: lineOf(label), matching: found);

/// The grip called [label] on the slide.
Finder gripOf(String label) => find.byWidgetPredicate(
  (widget) => widget is KnobGrip && widget.edit.spoken == label,
  description: "the grip of $label",
);
