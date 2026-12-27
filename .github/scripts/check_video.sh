#!/usr/bin/env bash
set -euo pipefail

mkdir -p build/started/video
ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=480x270:rate=24 \
  -f lavfi -i sine=frequency=660:sample_rate=48000:duration=3 \
  -t 3 -c:v libx264 -pix_fmt yuv420p -c:a aac build/started/video/clip.mp4
echo broken > build/started/video/broken.mp4
(
  cd apps/launcher
  cp ../../build/started/video/clip.mp4 .
  sed -i '/^flutter:$/a\  assets: [clip.mp4]' pubspec.yaml
  flutter pub add presentor_video --offline
  cp ../../packages/presentor_video/tool/playback.dart lib/playback.dart
  cat >lib/check_video.dart <<'DART'
import "package:launcher/playback.dart";
import "package:presentor_launcher/presentor_launcher.dart";

void main() => runLauncher({"playback": playback});
DART
  cat >>windows/CMakeLists.txt <<'CMAKE'

add_executable(check_frame ../../../packages/presentor_video/tool/windows_frame_test.cpp)
add_dependencies(launcher check_frame)
CMAKE
  flutter build windows --release --no-pub -t lib/check_video.dart --dart-define=TALK=playback
)
apps/launcher/build/windows/x64/Release/check_frame.exe
app=apps/launcher/build/windows/x64/runner/Release
python - "$app/presentor_video_plugin.dll" <<'PYTHON'
import pathlib, sys
plugin = pathlib.Path(sys.argv[1]).read_bytes().lower()
if b"mfplat.dll\0" in plugin:
    sys.exit("The Windows loader requires Media Foundation before the first slide.")
PYTHON

if powershell -NoProfile -Command 'if ((Get-WindowsFeature Server-Media-Foundation).Installed) { exit 1 }'; then
  ffmpeg -loglevel error -y -i build/started/video/clip.mp4 -frames:v 1 build/started/video/poster.png
  VIDEO_POSTER="$(cygpath -m "$PWD/build/started/video")" dart run tool/start_app.dart "$app/launcher.exe" build/started/poster
  grep -F 'Passed poster' build/started/poster/app.log
  grep -F 'Media Feature Pack' build/started/poster/app.log
fi
