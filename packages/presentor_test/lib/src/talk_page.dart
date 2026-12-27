import "dart:convert";
import "dart:io";
import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/fonts.dart";
import "package:presentor_test/src/take.dart";

/// How wide the picture of a talk is where its link is shared, in pixels.
const _pictureWidth = 1200;

/// Writes the [TalkPage] of [deck], with a picture of its first slide at
/// rest, to the JSON file [page], as `presentor build <talk> web` asks.
///
/// Call it from the `main` of a test file.
void describeTalkPage(Deck deck, {required String page}) {
  setUpAll(loadAppFonts);
  testWidgets("describes a talk for its page", timeout: Timeout.none, (
    tester,
  ) async {
    final picture = File("$page.png");
    if (deck.slides.isNotEmpty) {
      final take = await tester.take(deck, 0);
      await take.seek(
        stage: take.script.length - 1,
        time: take.script.last.duration,
      );
      picture.writeAsBytesSync(
        await take.png(scale: _pictureWidth / deck.canvasSize.width),
      );
    }
    File(page).writeAsStringSync(
      jsonEncode(
        TalkPage(
          title: deck.title,
          light: _colorsOf(deck, Brightness.light),
          dark: _colorsOf(deck, Brightness.dark),
          picture: picture.existsSync() ? picture.path : null,
        ),
      ),
    );
  });
}

PageColors _colorsOf(Deck deck, Brightness brightness) {
  final colors = deck.themeFor(brightness).colorScheme;
  return PageColors(
    paper: colors.surface._hex,
    ink: colors.onSurface._hex,
    accent: colors.primary._hex,
  );
}

extension on Color {
  String get _hex =>
      "#${(toARGB32() & 0xffffff).toRadixString(16).padLeft(6, "0")}";
}
