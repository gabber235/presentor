#pragma once

#include <flutter_plugin_registrar.h>

#ifdef FLUTTER_PLUGIN_IMPL
#define PRESENTOR_VIDEO_EXPORT __declspec(dllexport)
#else
#define PRESENTOR_VIDEO_EXPORT __declspec(dllimport)
#endif

extern "C" PRESENTOR_VIDEO_EXPORT void PresentorVideoPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar);
