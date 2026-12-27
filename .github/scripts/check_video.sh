#!/usr/bin/env bash
set -euo pipefail

mkdir -p build/started/video
export VIDEO_CHECK="$(cygpath -m "$PWD/build/started/video")"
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
  flutter build windows --release --no-pub -t lib/check_video.dart --dart-define=TALK=playback
)
dart run tool/start_app.dart apps/launcher/build/windows/x64/runner/Release/launcher.exe build/started/video
