import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/run_launcher.dart";
import "package:presentor_launcher/src/slide_thumbnail.dart";
import "package:presentor_launcher/src/style_choice.dart";
import "package:presentor_launcher/src/style_file_io.dart";
import "package:presentor_launcher/src/style_picker.dart";

/// A starter deck of templates, styled only by its colours and background.
final _starter = Deck(
  title: "Tiles",
  colors: SlideColors.ocean,
  background: SlideBackground.sky,
  slides: [
    const SplashScreenSlide(
      id: "SplashScreenSlide",
      title: "Tiles",
      subtitle: "A starter deck",
    ),
    ContentSlide(
      id: "ContentSlide",
      title: "Three kinds",
      body: const _Cards(),
    ),
    ClosingSlide(
      id: "ClosingSlide",
      title: "Thank you",
      subtitle: "Questions?",
    ),
  ],
);

/// Three cards in a row, each with a word.
class _Cards extends StatelessWidget {
  const _Cards();

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: tokens.spacing.lg,
      children: [
        for (final word in ["Square", "Circle", "Arch"])
          SlideCard(width: 360, child: SlideHeading(word)),
      ],
    );
  }
}

/// Brand colours of a talks folder, as `presentor generate` writes them.
final _brand = SlideColors.custom(
  from: SlideColors.graphite,
  light: const CustomPalette(
    shapes: [Color(0xFF0B5FFF), Color(0xFFFFB020), Color(0xFF12B886)],
  ),
);

/// [_starter] in [_brand].
final _branded = _starter.withStyle(
  colors: _brand,
  background: _starter.background,
);

const _pubspec = """
name: tiles_talks
# The talks of the tiles series.
publish_to: none

environment:
  sdk: ^3.10.0

workspace:
  - talks/tiles   # the first talk
  - launcher

dev_dependencies:
  lints: ^6.0.0
""";

extension on WidgetTester {
  Future<void> pumpStylePicker({
    Deck? deck,
    StyleSaver? save,
    VoidCallback? onClosed,
  }) async {
    view.physicalSize = const Size(1440, 900);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        home: Material(
          color: const Color(0xFF0E1726),
          child: StylePicker(
            deck: deck ?? _starter,
            scale: 1,
            save: save,
            onClosed: onClosed ?? () {},
          ),
        ),
      ),
    );
    await pump(const Duration(milliseconds: 100));
    await pump(const Duration(milliseconds: 100));
  }

  /// The decks the thumbnails show, in the order of the screen.
  List<Deck> get previewDecks => widgetList<SlideThumbnail>(
    find.byType(SlideThumbnail),
  ).map((thumbnail) => thumbnail.deck).toList();

  /// The preset whose column is marked as picked.
  String get pickedPreset => widgetList<PresetColumn>(
    find.byType(PresetColumn),
  ).singleWhere((column) => column.selected).name;

  /// Lets the thumbnails settle so no capture timer outlives the test.
  Future<void> settleThumbnails() => pump(const Duration(seconds: 3));
}

void main() {
  group("StyleChoice", () {
    test("reads the preset and background of a deck", () {
      expect(
        StyleChoice.of(_starter),
        const StyleChoice(colors: "ocean", background: "sky"),
        reason: "The picker should open on the style the deck has now",
      );
      expect(
        StyleChoice.of(const Deck(title: "Plain", slides: [])),
        const StyleChoice(colors: "sky", background: "paper"),
        reason: "A deck with no style is sky colours on paper",
      );
    });

    test("reads colours of the deck's own", () {
      final choice = StyleChoice.of(_branded);
      expect(choice.isOwn, isTrue, reason: "brand colours are no preset");
      expect(
        choice.slideColors,
        same(_brand),
        reason: "the previews show the deck's own colours",
      );
    });

    test("keeps own colours and writes only the background", () {
      final pubspec = _pubspec.replaceFirst(
        "dev_dependencies:",
        "presentor:\n"
            "  style:\n"
            "    colors:\n"
            "      from: graphite\n"
            '      ink: "#101828"\n'
            "    background: paper\n"
            "\n"
            "dev_dependencies:",
      );
      final written = StyleChoice.own(
        _brand,
        background: "sky",
      ).writeInto(pubspec);
      expect(
        written,
        pubspec.replaceFirst("background: paper", "background: sky"),
        reason: "the own colours in the pubspec must stay as they are",
      );
      expect(
        StyleChoice.own(_brand, background: "sky").yaml,
        isNot(contains("colors")),
        reason: "the section to paste leaves the colours alone",
      );
    });

    test("adds a presentor section and keeps the rest of the file", () {
      final written = const StyleChoice(
        colors: "ember",
        background: "paper",
      ).writeInto(_pubspec);

      expect(
        written,
        startsWith(_pubspec),
        reason: "Every key, comment and blank line should stay as it was",
      );
      expect(
        written.substring(_pubspec.length),
        "presentor:\n  style:\n    colors: ember\n    background: paper\n",
        reason: "The style should be added as a block section at the end",
      );
    });

    test("adds a style to a presentor section that has none", () {
      const pubspec = "name: talks\npresentor:\n  launcher: false\n";
      final written = const StyleChoice(
        colors: "graphite",
        background: "sky",
      ).writeInto(pubspec);

      expect(
        written,
        contains("  launcher: false\n"),
        reason: "Other presentor settings should stay",
      );
      expect(
        written,
        contains("  style:\n    colors: graphite\n    background: sky\n"),
        reason: "The style should be added inside presentor:",
      );
    });

    test("replaces only the style values that change", () {
      final pubspec = _pubspec.replaceFirst(
        "dev_dependencies:",
        "presentor:\n"
            "  style:\n"
            "    colors: sky   # the default\n"
            "    background: paper\n"
            "\n"
            "dev_dependencies:",
      );
      final written = const StyleChoice(
        colors: "ocean",
        background: "paper",
      ).writeInto(pubspec);

      expect(
        written,
        pubspec.replaceFirst("colors: sky ", "colors: ocean "),
        reason: "Only the colours should change, comments included",
      );
    });

    test("saves into the root pubspec of the folder", () async {
      final folder = await Directory.systemTemp.createTemp("style_picker");
      addTearDown(() => folder.delete(recursive: true));
      final pubspec = File("${folder.path}/pubspec.yaml")
        ..writeAsStringSync(_pubspec);

      final talk = Directory("${folder.path}/inherited")..createSync();
      final local = File("${talk.path}/pubspec.yaml")
        ..writeAsStringSync("name: inherited\npresentor:\n  deck: talk\n");

      final path = await saveStyle(
        folder.path,
        const StyleChoice(colors: "ember", background: "sky"),
        talk: talk.path,
      );

      expect(
        local.readAsStringSync(),
        isNot(contains("style:")),
        reason: "a talk that inherits the style must continue to follow it",
      );
      expect(
        path,
        pubspec.path,
        reason: "The saver should say which file it wrote",
      );
      expect(
        pubspec.readAsStringSync(),
        "${_pubspec}presentor:\n  style:\n    colors: ember\n"
        "    background: sky\n",
        reason: "The style should be written and the rest kept",
      );
    });
  });

  group("style picker", () {
    testWidgets("styles fit a classroom laptop window", (tester) async {
      await tester.pumpStylePicker();
      tester.view.physicalSize = const Size(760, 540);
      await tester.pump();
      await tester.tap(find.text("Chart"));
      await tester.settleThumbnails();
      expect(
        tester.takeException(),
        isNull,
        reason: "Examples and actions should fit a small window",
      );
    });

    testWidgets("compares three examples and browses the selected deck", (
      tester,
    ) async {
      await tester.pumpStylePicker();
      Iterable<int> slides() => tester
          .widgetList<SlideThumbnail>(find.byType(SlideThumbnail))
          .map((thumbnail) => thumbnail.slide);
      for (final (label, index) in [
        ("Title", 0),
        ("Content", 1),
        ("Chart", 2),
      ]) {
        await tester.tap(find.text(label));
        await tester.pump();
        expect(
          slides(),
          everyElement(index),
          reason: "All palettes must preview the same example",
        );
      }
      await tester.tap(find.text("This talk"));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pump();
      expect(
        slides(),
        everyElement(1),
        reason: "The next slide should be shown for each preset",
      );
      expect(
        tester.previewDecks.first.slides,
        same(_starter.slides),
        reason: "This talk should return from the examples to the deck",
      );
      await tester.settleThumbnails();
    });

    testWidgets("This talk keeps secrets hidden across every palette", (
      tester,
    ) async {
      final seen = <bool>[];
      final deck = Deck(
        title: "Quiz",
        secrets: true,
        reducesMotion: true,
        slides: [
          ContentSlide(
            id: "answer",
            title: "Answer",
            body: Builder(
              builder: (context) {
                seen.add(SecretMode.hiddenOf(context));
                return const SizedBox.shrink();
              },
            ),
          ),
        ],
      );
      await tester.pumpStylePicker(deck: deck);
      await tester.tap(find.text("Chart"));
      await tester.pump();
      await tester.tap(find.text("This talk"));
      await tester.settleThumbnails();
      expect(seen, isNotEmpty, reason: "the real slide must be drawn");
      expect(
        seen,
        everyElement(isTrue),
        reason: "a style preview must never reveal an answer",
      );
      expect(
        tester.previewDecks.map((deck) => deck.reducesMotion),
        everyElement(isTrue),
        reason: "each preview must respect the deck's motion setting",
      );
    });

    testWidgets("previews every preset light and dark", (tester) async {
      await tester.pumpStylePicker();

      final names = tester
          .widgetList<PresetColumn>(find.byType(PresetColumn))
          .map((column) => column.name);
      expect(
        names,
        SlideColors.presets.keys,
        reason: "Every colour preset should have a column, in preset order",
      );
      final decks = tester.previewDecks;
      expect(decks.map((deck) => deck.colors), [
        for (final preset in SlideColors.presets.values) ...[preset, preset],
      ], reason: "Each preset should show two thumbnails in its own colours");
      expect(
        decks.map((deck) => deck.background),
        everyElement(SlideBackground.sky),
        reason: "The previews should start on the background the deck has",
      );
      expect(
        decks.map((deck) => deck.slides),
        everyElement(same(_starter.slides)),
        reason: "The previews should show the real slides of the deck",
      );
      expect(
        tester.pickedPreset,
        "ocean",
        reason: "The deck's own preset should start out picked",
      );
      await tester.settleThumbnails();
    });

    testWidgets("shows own colours first and picked", (tester) async {
      await tester.pumpStylePicker(deck: _branded);

      expect(
        tester
            .widgetList<PresetColumn>(find.byType(PresetColumn))
            .map((column) => column.name),
        [StyleChoice.ownName, ...SlideColors.presets.keys],
        reason: "the folder's own look comes before the presets",
      );
      expect(
        tester.pickedPreset,
        StyleChoice.ownName,
        reason: "the look the deck has now starts out picked",
      );
      expect(
        find.text("Your own"),
        findsOneWidget,
        reason: "the own look is named for what it is",
      );
      expect(
        tester.previewDecks.first.colors,
        same(_brand),
        reason: "its thumbnails show the deck's own colours",
      );
      await tester.settleThumbnails();
    });

    testWidgets("asks before a preset replaces own colours", (tester) async {
      final saved = <StyleChoice>[];
      await tester.pumpStylePicker(
        deck: _branded,
        save: (choice) async {
          saved.add(choice);
          return "/talks/pubspec.yaml";
        },
      );

      await tester.tap(find.text("Ember"));
      await tester.pump();
      await tester.tap(find.text("Use this style"));
      await tester.pump();
      expect(saved, isEmpty, reason: "the first press only warns");
      expect(
        find.textContaining("replaces your own colours"),
        findsOneWidget,
        reason: "the picker says what saving would overwrite",
      );

      await tester.tap(find.text("Replace"));
      await tester.pump();
      expect(saved, [
        const StyleChoice(colors: "ember", background: "sky"),
      ], reason: "confirming saves the preset");
      await tester.settleThumbnails();
    });

    testWidgets("saves own colours without asking", (tester) async {
      final saved = <StyleChoice>[];
      await tester.pumpStylePicker(
        deck: _branded,
        save: (choice) async {
          saved.add(choice);
          return "/talks/pubspec.yaml";
        },
      );

      await tester.tap(find.text("Paper"));
      await tester.pump();
      await tester.tap(find.text("Use this style"));
      await tester.pump();
      expect(saved, [
        StyleChoice.own(_brand, background: "paper"),
      ], reason: "a new background over own colours replaces nothing");
      await tester.settleThumbnails();
    });

    testWidgets("picking a background updates the previews", (tester) async {
      await tester.pumpStylePicker();

      await tester.tap(find.text("Paper"));
      await tester.pump();

      expect(
        tester.previewDecks.map((deck) => deck.background),
        everyElement(isNull),
        reason: "Every preview should switch to the plain paper",
      );
      await tester.settleThumbnails();
    });

    testWidgets("saves the picked style", (tester) async {
      final saved = <StyleChoice>[];
      await tester.pumpStylePicker(
        save: (choice) async {
          saved.add(choice);
          return "/talks/pubspec.yaml";
        },
      );

      await tester.tap(find.text("Ember"));
      await tester.pump();
      expect(
        tester.pickedPreset,
        "ember",
        reason: "Tapping a preset should pick it",
      );
      await tester.tap(find.text("Use this style"));
      await tester.pump();

      expect(saved, [
        const StyleChoice(colors: "ember", background: "sky"),
      ], reason: "The picked preset and background should be saved");
      expect(
        find.textContaining("Run presentor generate"),
        findsOneWidget,
        reason: "The picker should say how to apply the saved style",
      );
      await tester.settleThumbnails();
    });

    testWidgets("shows the YAML to paste without a folder", (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == "Clipboard.setData") {
            copied = (call.arguments as Map)["text"] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpStylePicker();

      await tester.tap(find.text("Graphite"));
      await tester.pump();
      const yaml =
          "presentor:\n  style:\n    colors: graphite\n    background: sky\n";
      expect(
        find.text(yaml.trimRight()),
        findsOneWidget,
        reason: "The section to paste should follow the picked preset",
      );
      expect(
        find.text("Use this style"),
        findsNothing,
        reason: "There is no folder to save into",
      );
      await tester.tap(find.text("Copy YAML"));
      await tester.pump();
      expect(copied, yaml, reason: "Copy should put the section on the board");
      await tester.settleThumbnails();
    });

    testWidgets("a talk with its own style saves only in that talk", (
      tester,
    ) async {
      final root = Directory.systemTemp.createTempSync("styled_talk");
      addTearDown(() => root.deleteSync(recursive: true));
      final folder = Directory("${root.path}/tiles")..createSync();
      final shared = File("${root.path}/pubspec.yaml")
        ..writeAsStringSync(_pubspec);
      final local = File("${folder.path}/pubspec.yaml")
        ..writeAsStringSync(
          "name: tiles\npresentor:\n  style:\n    colors: ocean\n",
        );
      final launcher = launcherOf(
        {"tiles": _starter},
        folders: {"tiles": folder.path},
        talksRoot: root.path,
        follow: (_, {start = const {}, library}) => {},
      );
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(launcher.app);
      await tester.pump();
      await tester.tap(find.text("Style"));
      await tester.pump();
      await tester.tap(find.text("Ember"));
      await tester.pump();
      final picker = tester.widget<StylePicker>(find.byType(StylePicker));
      await tester.runAsync(
        () =>
            picker.save!(const StyleChoice(colors: "ember", background: "sky")),
      );
      expect(
        shared.readAsStringSync(),
        _pubspec,
        reason: "other talks must retain the shared style",
      );
      expect(
        local.readAsStringSync(),
        contains("colors: ember"),
        reason: "the selected talk must play the new colours",
      );
      await tester.settleThumbnails();
    });

    testWidgets("opens from the picker and closes with escape", (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LauncherApp(
          talks: {"starter": _starter},
          themeMemory: ThemeModeMemory.none,
        ),
      );
      await tester.pump();

      await tester.tap(find.text("Style"));
      await tester.pump();
      expect(
        find.byType(StylePicker),
        findsOneWidget,
        reason: "The Style button should open the style picker",
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(
        find.byType(StylePicker),
        findsNothing,
        reason: "Escape should go back to the deck stage",
      );
      expect(
        find.text("Start presentation"),
        findsOneWidget,
        reason: "The deck stage should be back",
      );
      await tester.settleThumbnails();
    });

    for (final background in StyleChoice.backgrounds) {
      testWidgets("looks right on $background", (tester) async {
        await tester.pumpStylePicker(
          save: background == "sky" ? (choice) async => "" : null,
        );
        if (background == "paper") {
          await tester.tap(find.text("Paper"));
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(seconds: 1));
        }

        await tester.tap(find.text("Chart"));
        await tester.settleThumbnails();
        await expectLater(
          find.byType(StylePicker),
          matchesGoldenFile("goldens/style_picker_$background.png"),
        );
        await tester.settleThumbnails();
      });
    }
  });
}
