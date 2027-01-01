import "dart:io";

import "package:presentor_cli/src/doctor/doctor_finding.dart";

/// Whether this Linux computer has what a talk with video needs to build and
/// to play.
DoctorFinding linuxVideoFinding() {
  const check = "GStreamer";
  const install =
      "On Debian or Ubuntu run sudo apt install pkg-config "
      "libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev gstreamer1.0-tools "
      "gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-libav "
      "or install the matching packages for your distribution.";
  bool available(String tool, List<String> arguments) {
    try {
      return Process.runSync(tool, arguments).exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  if (!available("pkg-config", const [
    "--exists",
    "gstreamer-1.0",
    "gstreamer-video-1.0",
    "gstreamer-app-1.0",
    "gstreamer-pbutils-1.0",
  ])) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "Linux talks with video need GStreamer development files to build.",
      install,
    );
  }
  for (final element in ["playbin3", "appsink", "qtdemux"]) {
    if (available("gst-inspect-1.0", ["--exists", element])) continue;
    return DoctorFinding(
      check,
      DoctorLevel.warning,
      "Cannot find $element with gst-inspect-1.0. Videos may only show their posters.",
      install,
    );
  }
  return const DoctorFinding(
    check,
    DoctorLevel.ok,
    "The Linux video player is installed. Playback depends on the system codecs.",
  );
}
