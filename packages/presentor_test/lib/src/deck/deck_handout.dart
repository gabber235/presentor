import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/view_size.dart";

/// `presentor build <talk> pdf`.
extension DeckHandout on DeckSession {
  /// The handout the launcher's Export handout saves, made by the same
  /// [HandoutRenderer]: one page per break point, written into the output
  /// folder, with the PDF's path on the last line.
  Future<ToolReport> handout() async {
    tester.sizeView(deck.canvasSize);
    SavedHandout? saved;
    (Object, StackTrace)? failed;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: HandoutRenderer(
          deck: deck,
          folder: out,
          brightness: themes.single,
          pixelRatio: scaleOf(request.width) ?? 1,
          onSaved: (handout) => saved = handout,
          onFailed: (error, stack) => failed = (error, stack),
        ),
      ),
    );
    // The renderer writes files and compresses pages for real, so real time
    // passes between frames until it is done.
    while (saved == null) {
      if (failed case (final error, final stack)?) {
        Error.throwWithStackTrace(error, stack);
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    final (:pdf, :pages, :placeholders) = saved!;
    final missing = [for (final slide in placeholders) slide + 1];
    return ToolReport(
      [
        "${deck.title}: ${pages.length} pages, one per break point",
        if (missing.isNotEmpty)
          "placeholder pages (live content, or a slide that cannot be drawn): "
              "slides ${missing.join(", ")}",
        pdf.path,
      ].join("\n"),
      {
        "pdf": pdf.path,
        "pages": [for (final page in pages) page.path],
        "placeholders": missing,
      },
    );
  }
}
