import "dart:convert";

import "package:presentor_cli/src/create/runner_files.dart";

/// The Linux runner, which only a launcher that draws 3D changes.
const linuxRunner = "linux/runner/my_application.cc";

/// The header only a launcher that draws 3D has, which [linuxRunner] includes
/// then.
const amdHeader = "linux/runner/amd_lost_depth.h";

/// The runner files by their path in the launcher, for a launcher whose talks
/// draw in 3D: those of every launcher ([runnerFiles]) with the lines that
/// switch on Flutter GPU, which 3D is drawn with, and on Linux what keeps
/// blocks of depth from getting lost on an AMD card.
final Map<String, String> spaceRunnerFiles = {
  amdHeader: _keepsDepth,
  for (final MapEntry(key: path, value: text) in {
    linuxRunner: plainLinuxRunner,
    ...runnerFiles,
  }.entries)
    path: text._withSpace(path),
};

/// The runner files that 3D changes as they are without it, by their path in
/// the launcher.
final Map<String, String> plainRunners = {
  for (final path in _switches.keys)
    path: path == linuxRunner ? plainLinuxRunner : runnerFiles[path]!,
};

/// What a runner file says about 3D.
///
/// Nobody can tell from the text of a runner that a person changed what it does
/// exactly. So 3D is only ever taken out of one that [isAsWritten], by putting
/// the plain one in its place.
extension SpaceInRunner on String {
  /// Whether this is the runner file at [path] as Presentor writes it for 3D,
  /// with any line endings.
  bool isAsWritten(String path) =>
      replaceAll("\r\n", "\n") == spaceRunnerFiles[path];

  /// Whether this runner file at [path] holds the lines with which Presentor
  /// switches on Flutter GPU ([gpuSwitch]), each as a line of its own.
  bool switchesOnGpu(String path) => _holds(gpuSwitch(path));

  /// Whether this Linux runner holds the line that keeps blocks of depth from
  /// getting lost on an AMD card.
  bool get keepsDepth => _holds("KeepDepthOnAmdCards();");

  /// Whether this names [amdHeader] or what is in it.
  bool get namesAmdHeader =>
      contains("amd_lost_depth") || contains("KeepDepthOnAmdCards");

  bool _holds(String lines) {
    final own = LineSplitter.split(
      this,
    ).map((line) => line.trim()).where((line) => line.isNotEmpty);
    return "\n${own.join("\n")}".contains("\n$lines");
  }

  String _withSpace(String path) => [...?_lines[path]].fold(this, (text, part) {
    final at = text.indexOf(part.after);
    if (at < 0) throw StateError("$path has no line ${part.after}");
    final end = at + part.after.length;
    return text.replaceRange(end, end, part.lines);
  });
}

/// The lines that switch on Flutter GPU, which 3D is drawn with, in the runner
/// file at [path] of [plainRunners]. The web needs nothing.
String gpuSwitch(String path) => _switches[path]!;

const _switches = {
  linuxRunner: "fl_dart_project_set_enable_flutter_gpu(project, TRUE);",
  "macos/Runner/Info.plist": "<key>FLTEnableFlutterGPU</key>\n<true/>",
  "windows/runner/main.cpp": "project.set_enable_flutter_gpu(true);",
};

/// The lines each runner file gets, and what they come right after.
const _lines = <String, List<({String after, String lines})>>{
  linuxRunner: [
    (
      after: "",
      lines: """
// Managed by Presentor: presentor create wrote this file so a talk can
// draw in 3D. See the README at the root of the talks folder.
""",
    ),
    (
      after: "#include <flutter_linux/flutter_linux.h>\n\n",
      lines: '#include "amd_lost_depth.h"\n',
    ),
    (
      after: "  g_autoptr(FlDartProject) project = fl_dart_project_new();\n",
      lines: """
  // Presentor: a talk with 3D (package:presentor_3d) draws with Flutter GPU.
  fl_dart_project_set_enable_flutter_gpu(project, TRUE);
""",
    ),
    (
      after: "MyApplication* my_application_new() {\n",
      lines: "  KeepDepthOnAmdCards();\n\n",
    ),
  ],
  "macos/Runner/Info.plist": [
    (
      after: "<string>\$(FLUTTER_BUILD_NUMBER)</string>\n",
      lines: "\t<key>FLTEnableFlutterGPU</key>\n\t<true/>\n",
    ),
  ],
  "windows/runner/main.cpp": [
    (
      after: '  flutter::DartProject project(L"data");\n\n',
      lines: """
  // Presentor: a talk with 3D (package:presentor_3d) draws with Flutter GPU.
  project.set_enable_flutter_gpu(true);

""",
    ),
  ],
};

const _keepsDepth = '''
// Managed by Presentor: presentor create wrote this file so a talk can
// draw in 3D. See the README at the root of the talks folder.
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
''';

/// The Linux runner as `flutter create` makes it, for a launcher that no
/// longer draws in 3D.
const plainLinuxRunner = '''
#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "launcher");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
''';
