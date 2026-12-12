import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Whether the launcher can export handouts here: not on the web, which has
/// no file system to save them in.
const canExportHandouts = false;

/// Never shown, since [canExportHandouts] is false.
Widget handoutExport({
  required Deck deck,
  required double scale,
  required VoidCallback onClosed,
  Key? key,
}) => throw UnsupportedError("Handouts cannot be exported on the web");
