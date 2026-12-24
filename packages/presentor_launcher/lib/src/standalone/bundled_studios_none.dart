import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// A web page plays no studio sound, as the studio itself plays none there.
Map<String, TalkStudio> bundledStudios(
  Map<String, StudioLayer> built, {
  String? folder,
}) => const {};
