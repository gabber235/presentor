import "package:presentor_launcher/src/studio/studio_session.dart";

/// On the web there is no studio file to write: the studio stays closed.
StudioSession Function()? studioSessionOf(
  String folder,
  StudioFile Function()? writer,
) => null;
