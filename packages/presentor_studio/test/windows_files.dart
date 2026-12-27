import "dart:io";

/// Why a test that replaces a studio file while a store has it open does not
/// run on Windows, or `null` where it does: Windows leaves a file that is open
/// where it is, so git says it cannot replace it and the store sees nothing.
final Object? replacedWhileOpen = Platform.isWindows
    ? "Windows does not replace a file that is open"
    : null;
