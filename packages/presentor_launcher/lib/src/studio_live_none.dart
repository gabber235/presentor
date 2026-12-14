import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// On the web there is no studio file to follow: every talk plays the
/// studio layer its build carries, so this follows none.
Map<String, ValueListenable<StudioSnapshot>> followStudios(
  Map<String, String> files, {
  Map<String, StudioLayer> start = const {},
}) => const {};
