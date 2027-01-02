#ifndef RUNNER_AMD_LOST_DEPTH_H_
#define RUNNER_AMD_LOST_DEPTH_H_

#include <dirent.h>
#include <stdlib.h>

#include <fstream>
#include <string>

// Workaround for blocks of depth that get lost on AMD cards on Linux.
//
// Seen on a Radeon RX 5700 XT (Navi 10, driver radeonsi) with Mesa 25.2.8,
// 26.2.7, 26.3.0 and 26.3.3: about one picture in 60 of a 3D scene has blocks
// of 8 by 8 dots where a surface is missing and what lies behind shows through.
// With AMD_DEBUG=nohyperz, which has the driver keep depth unpacked, no picture
// had one. Older cards and older Mesa were not tried.
//
// Not proven: that a command buffer which ends in the middle of a depth pass
// loses the packed depth, and whether Mesa, the kernel or the card does it.
//
// To see whether this can go, take the oldest Mesa that talks have to run on by
// then, on a Navi 10 card. Start the example talk "A Light on the Water" with
// AMD_DEBUG= set to nothing, which switches this off, and film its seconds 43
// to 46, the second plane, at least ten times. Every film has to be the same,
// without a missing block. Then these go together: this file, its include and
// the call of KeepDepthOnAmdCards in my_application.cc, and in Presentor itself
// also their template in space_runner_files.dart, their line in
// folder_template.dart, their check in space_checks.dart, the variable in
// graphics_card.dart, the same files of the example of presentor_3d and
// amd_lost_depth_test.dart.

// Whether a card below the folder drm is made by AMD.
inline bool HasAmdCard(const std::string& drm) {
  DIR* folder = opendir(drm.c_str());
  if (folder == nullptr) return false;
  bool found = false;
  while (const dirent* card = found ? nullptr : readdir(folder)) {
    std::ifstream file(drm + "/" + card->d_name + "/device/vendor");
    std::string vendor;
    found = file >> vendor && vendor == "0x1002";
  }
  closedir(folder);
  return found;
}

// Has to run before anything opens the display, as the driver reads AMD_DEBUG
// once, when it starts. A value that is already set stays, also an empty one.
inline void KeepDepthOnAmdCards(const std::string& drm = "/sys/class/drm") {
  if (HasAmdCard(drm)) setenv("AMD_DEBUG", "nohyperz", 0);
}

#endif  // RUNNER_AMD_LOST_DEPTH_H_
