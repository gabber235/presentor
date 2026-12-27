import "package:presentor_launcher/src/studio/take_preview.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// What draws a take with its archived code: nothing on the web, which cannot
/// run it.
TakePreviewRenderer? takePreviewRendererOf(
  TakeStore store,
  StoredTake stored, {
  required String? talkId,
  required String? workspacePath,
}) => null;
