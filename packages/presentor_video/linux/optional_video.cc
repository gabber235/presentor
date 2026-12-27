#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <video_player_linux/video_player_linux_plugin.h>

#include <cstring>

namespace {

void unavailable(FlMethodChannel*, FlMethodCall* call, gpointer) {
  if (std::strcmp(fl_method_call_get_name(call), "init") == 0) {
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }
  fl_method_call_respond_error(call, "missing_gstreamer",
                               "Install GStreamer to play video on Linux.",
                               nullptr, nullptr);
}

}

extern "C" void __wrap_video_player_linux_plugin_register_with_registrar(
    FlPluginRegistrar* registrar) {
  void* library = dlopen("libvideo_player_linux_plugin.so", RTLD_NOW | RTLD_LOCAL);
  if (library != nullptr) {
    using Register = decltype(&video_player_linux_plugin_register_with_registrar);
    auto register_plugin = reinterpret_cast<Register>(
        dlsym(library, "video_player_linux_plugin_register_with_registrar"));
    if (register_plugin != nullptr) {
      register_plugin(registrar);
      return;
    }
  }

  g_warning("Video unavailable: %s", dlerror());
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(registrar),
      "plugins.flutter.io/video_player_linux", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, unavailable, nullptr, nullptr);
}
