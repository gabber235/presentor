import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// On the web there is no studio file to follow: every talk plays the
/// settings its build carries, so this follows none.
Map<String, ValueListenable<Overrides>> followStudios(
  Map<String, String> files, {
  Map<String, Overrides> start = const {},
}) => const {};
