#ifndef RUNNER_AMD_LOST_DEPTH_H_
#define RUNNER_AMD_LOST_DEPTH_H_

#include <dirent.h>
#include <stdlib.h>

#include <fstream>
#include <string>

// Workaround for AMD's OpenGL driver (radeonsi, seen with Mesa 25.2 to 26.3 on
// a Navi 10 card): now and then blocks of 8 by 8 dots lose the depth of a 3D
// picture, and what lies behind shows through. It happens when the driver
// starts a new command buffer in the middle of a depth pass. AMD_DEBUG=nohyperz
// keeps depth out of the packed form that gets lost.
//
// Remove this file, and its include and call in my_application.cc, once the
// oldest Mesa that talks run on keeps the depth of a pass that goes on in the
// next command buffer. To test that Mesa, start a talk with 3D with AMD_DEBUG
// set to nothing and film the same moments several times: every film has to
// come out the same.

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
