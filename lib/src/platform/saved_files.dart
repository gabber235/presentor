/// How Presentor keeps what a show would lose: scores, rehearsals and the
/// values of a recovery. Unlike the settings of the user these throw an
/// [Exception] when a file is there but cannot be used, so that a damaged
/// file is never taken for a missing one. On the web nothing is kept.
library;

import "dart:convert";

import "package:crypto/crypto.dart";
import "package:presentor/src/platform/saved_files_none.dart"
    if (dart.library.io) "package:presentor/src/platform/saved_files_io.dart";

export "package:presentor/src/platform/saved_files_none.dart"
    if (dart.library.io) "package:presentor/src/platform/saved_files_io.dart";

/// Puts [text] in the file at [path], all of it or nothing. A file there that
/// does not read, or whose text is not one that [isKnown], is first set aside
/// ([setAsideSaved]).
///
/// Throws an [Exception] when either fails; the file that was there is then
/// still there, or beside itself under its new name.
void replaceKnown(
  String path,
  String text, {
  required bool Function(String text) isKnown,
}) {
  if (!_reads(path, isKnown)) setAsideSaved(path);
  replaceSaved(path, text);
}

bool _reads(String path, bool Function(String text) isKnown) {
  try {
    final text = readSaved(path);
    return text == null || isKnown(text);
  } on Exception {
    return false;
  }
}

/// The name of the file for what is called [name]: one that every computer
/// takes, that people recognise, and that no other name shares, also not on a
/// disk that takes capitals and small letters for the same.
String savedNameOf(String name) {
  final words = name.replaceAll(RegExp("[^A-Za-z0-9]+"), "_");
  final start = words.length > 40 ? words.substring(0, 40) : words;
  final digest = "${sha256.convert(utf8.encode(name))}".substring(0, 16);
  return "${start}_$digest";
}
