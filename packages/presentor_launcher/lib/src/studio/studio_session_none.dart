import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// On the web there is no studio file to write: the studio stays closed.
StudioSession? openStudioSession(
  String folder,
  ValueListenable<StudioLayer> layer,
) => null;
