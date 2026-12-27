/// Starts a built desktop app, waits until its window shows a slide, and keeps
/// a picture of the window and what the app printed.
///
///     dart run tool/start_app.dart <app> <folder for picture.png and app.log>
///
/// Exits with 1 when the app stops, or when its window stays blank for
/// [_patience]. On Linux it reads the X display of `DISPLAY`, for example from
/// `xvfb-run`, and needs ImageMagick.
library;

import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

const _patience = Duration(seconds: 90);
const _pause = Duration(seconds: 2);

/// The colours in a picture of a drawn slide. A window that never drew has a
/// handful: its background and its title bar.
const _drawnColours = 500;

Future<void> main(List<String> arguments) async {
  if (arguments.length != 2) {
    stderr.writeln("Usage: start_app.dart <app> <output folder>");
    exitCode = 64;
    return;
  }
  final out = Directory(arguments[1])..createSync(recursive: true);
  final log = File("${out.path}/app.log").openWrite();
  final app = await Process.start(_executableOf(arguments[0]), const []);
  final output = [
    for (final stream in [app.stdout, app.stderr])
      stream.transform(utf8.decoder).listen(log.write).asFuture<void>(),
  ];
  int? stopped;
  app.exitCode.then((code) => stopped = code).ignore();

  final waited = Stopwatch()..start();
  final video = Platform.environment.containsKey("VIDEO_CHECK");
  final playing = File("${out.path}/playing");
  final failed = File("${out.path}/failed");
  final passed = File("${out.path}/passed");
  var colours = 0;
  while (stopped == null &&
      (!video || !failed.existsSync()) &&
      (colours < _drawnColours || (video && !passed.existsSync())) &&
      waited.elapsed < _patience) {
    await Future<void>.delayed(video ? _pause ~/ 5 : _pause);
    if (video && (!playing.existsSync() || colours >= _drawnColours)) continue;
    colours = await _pictureOf(app.pid, out.path) ?? colours;
  }
  await Future<void>.delayed(_pause);
  final early = stopped;
  app.kill(ProcessSignal.sigkill);
  await app.exitCode;
  await Future.wait(output);
  await log.close();

  if (video && !passed.existsSync()) {
    final message = failed.existsSync()
        ? failed.readAsStringSync()
        : "Video check did not finish.";
    stderr.writeln(
      "$message\n${File("${out.path}/app.log").readAsStringSync()}",
    );
    exitCode = 1;
    return;
  }

  if (early != null) {
    stderr.writeln(
      "The app stopped by itself with exit code $early:\n"
      "${File("${out.path}/app.log").readAsStringSync()}",
    );
    exitCode = 1;
    return;
  }
  if (colours < _drawnColours) {
    stderr.writeln(
      "The app drew no slide in ${_patience.inSeconds} seconds: its window "
      "has $colours colours.",
    );
    exitCode = 1;
    return;
  }
  stdout.writeln(
    "The app drew a slide after ${waited.elapsed.inSeconds} seconds "
    "($colours colours).",
  );
}

String _executableOf(String app) {
  if (!app.endsWith(".app")) return app;
  return Directory("$app/Contents/MacOS").listSync().single.path;
}

/// Writes `picture.png` of the window of [process] into [folder] and returns
/// how many colours it has, or `null` while there is no window.
Future<int?> _pictureOf(int process, String folder) async {
  final bitmap = File("$folder/picture.bmp");
  if (bitmap.existsSync()) bitmap.deleteSync();
  final script = Platform.isWindows
      ? await _powershell(process, folder)
      : Platform.isMacOS
      ? await _screencapture(process, folder)
      : await _run("sh", [
          "-c",
          r'import -window root "$0/picture.png" && '
              r'convert "$0/picture.png" -type TrueColor BMP3:"$0/picture.bmp"',
          folder,
        ]);
  if (!script || !bitmap.existsSync()) return null;
  final colours = _coloursIn(bitmap.readAsBytesSync());
  bitmap.deleteSync();
  return colours;
}

Future<bool> _screencapture(int process, String folder) async {
  final finder = File("$folder/window.swift")
    ..writeAsStringSync("""
import CoreGraphics
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
for window in windows where window["kCGWindowOwnerPID"] as? Int == $process && window["kCGWindowLayer"] as? Int == 0 {
  print(window["kCGWindowNumber"]!)
  break
}
""");
  final found = await Process.run("swift", [finder.path]);
  finder.deleteSync();
  final window = "${found.stdout}".trim();
  if (window.isEmpty) return false;
  final picture = "$folder/picture.png";
  if (!await _run("screencapture", ["-x", "-o", "-l$window", picture])) {
    return false;
  }
  return _run("sips", [
    ...["-s", "format", "bmp", picture],
    ...["--out", "$folder/picture.bmp"],
  ]);
}

Future<bool> _powershell(int process, String folder) => _run("powershell", [
  "-NoProfile",
  "-Command",
  """
\$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public struct Rect { public int Left, Top, Right, Bottom; }
public static class Native {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
}
"@
[Native]::SetProcessDPIAware() | Out-Null
\$window = (Get-Process -Id $process).MainWindowHandle
if (\$window -eq [IntPtr]::Zero) { exit 1 }
[Native]::SetForegroundWindow(\$window) | Out-Null
\$rect = New-Object Rect
[Native]::GetWindowRect(\$window, [ref]\$rect) | Out-Null
\$bitmap = New-Object System.Drawing.Bitmap((\$rect.Right - \$rect.Left), (\$rect.Bottom - \$rect.Top))
[System.Drawing.Graphics]::FromImage(\$bitmap).CopyFromScreen(\$rect.Left, \$rect.Top, 0, 0, \$bitmap.Size)
\$bitmap.Save("$folder/picture.png", [System.Drawing.Imaging.ImageFormat]::Png)
\$bitmap.Save("$folder/picture.bmp", [System.Drawing.Imaging.ImageFormat]::Bmp)
""",
]);

Future<bool> _run(String executable, List<String> arguments) async {
  final process = await Process.start(executable, arguments);
  final said = process.stderr.transform(systemEncoding.decoder).join();
  process.stdout.drain<void>().ignore();
  final limit = Timer(_patience ~/ 3, () {
    process.kill(ProcessSignal.sigkill);
  });
  final code = await process.exitCode;
  limit.cancel();
  if (code != 0) {
    stderr.writeln("$executable stopped with $code: ${await said}");
  }
  return code == 0;
}

int _coloursIn(Uint8List bitmap) {
  final data = ByteData.sublistView(bitmap);
  final start = data.getUint32(10, Endian.little);
  final step = data.getUint16(28, Endian.little) ~/ 8;
  if (step < 3) return 0;
  return {
    for (var at = start; at + 2 < bitmap.length; at += step)
      bitmap[at] << 16 | bitmap[at + 1] << 8 | bitmap[at + 2],
  }.length;
}
