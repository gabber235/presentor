import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// On the web there is no studio file to follow: every talk plays the
/// studio layer its build carries, so this follows none.
Map<String, TalkStudio> followStudios(
  Map<String, String> files, {
  Map<String, StudioLayer> start = const {},
  String? library,
}) => const {};
