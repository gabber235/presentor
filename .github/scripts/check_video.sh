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
get_target_property(video presentor_video_plugin SOURCE_DIR)
file(READ "${video}/presentor_video_plugin.cpp" player)
string(REPLACE "mfplat.dll" "unavailable-mfplat.dll" player "${player}")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/no_media.cpp" "${player}")
add_library(no_media SHARED "${CMAKE_CURRENT_BINARY_DIR}/no_media.cpp")
apply_standard_settings(no_media)
target_compile_definitions(no_media PRIVATE FLUTTER_PLUGIN_IMPL NOMINMAX)
target_include_directories(no_media PRIVATE "${video}" "${video}/include")
get_target_property(deps presentor_video_plugin LINK_LIBRARIES)
if(mfplat IN_LIST deps)
  message(FATAL_ERROR "Media Foundation must be optional at startup")
endif()
target_link_libraries(no_media PRIVATE ${deps})
add_dependencies(launcher check_frame no_media)
CMAKE
  flutter build windows --release --no-pub -t lib/check_video.dart --dart-define=TALK=playback
)
build=apps/launcher/build/windows/x64
"$build/Release/check_frame.exe"
cp -R "$build/runner/Release" build/without-media
cp "$build/Release/no_media.dll" build/without-media/presentor_video_plugin.dll
ffmpeg -loglevel error -y -i build/started/video/clip.mp4 -vf negate -frames:v 1 build/started/video/poster.png
VIDEO_POSTER="$(cygpath -m "$PWD/build/started/video")" \
  dart run tool/start_app.dart build/without-media/launcher.exe build/started/poster
grep -F 'Passed poster' build/started/poster/app.log
grep -F 'Media Feature Pack' build/started/poster/app.log
