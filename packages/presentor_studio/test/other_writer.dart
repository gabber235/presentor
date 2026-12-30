import "dart:io";

import "package:sqlite3/sqlite3.dart";

/// Another process that writes to the database at the path it is given, and
/// says "wrote", or "locked" where a third one holds it.
void main(List<String> arguments) {
  final db = sqlite3.open(arguments.single);
  try {
    db
      ..execute("BEGIN IMMEDIATE")
      ..execute("COMMIT");
    stdout.write("wrote");
  } on SqliteException catch (error) {
    stdout.write(error.resultCode == 5 ? "locked" : "$error");
  } finally {
    db.close();
  }
}
