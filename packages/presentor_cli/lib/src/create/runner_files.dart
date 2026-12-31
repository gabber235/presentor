// The files of the launcher's native runner that differ from what
// `flutter create` makes, copied from apps/launcher of the Presentor
// repository: the engine starts without a window so Dart opens every
// window, the macOS app may write rehearsals and handouts, it may record a
// voice take with the microphone, every desktop app may draw 3D with Flutter
// GPU, on Linux without losing blocks of depth on an AMD card, and the web page shows how far it is with opening the talk.

/// The runner files `presentor create` writes over the ones `flutter
/// create` made, by their path in the launcher.
const runnerFiles = <String, String>{
  "linux/runner/amd_lost_depth.h": '''
// Managed by Presentor: presentor create wrote this file so a talk can
// draw in 3D. See the README at the root of the talks folder.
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
''',
  "linux/runner/my_application.cc": '''
// Managed by Presentor: presentor create wrote this file so a talk can
// draw in 3D. See the README at the root of the talks folder.
#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "amd_lost_depth.h"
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
  // Presentor: a talk with 3D (package:presentor_3d) draws with Flutter GPU.
  fl_dart_project_set_enable_flutter_gpu(project, TRUE);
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
  KeepDepthOnAmdCards();

  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
''',
  "macos/Runner/AppDelegate.swift": '''
// Managed by Presentor: presentor create wrote this file so the presenter
// view can open a window of its own. See the README at the root of the
// talks folder.
import Cocoa
import FlutterMacOS

import desktop_drop
import file_selector_macos

private final class WindowRegistrar: NSObject, FlutterPluginRegistrar {
  private let base: FlutterPluginRegistrar
  private weak var window: NSWindow?

  init(_ base: FlutterPluginRegistrar, window: NSWindow) {
    self.base = base
    self.window = window
  }

  var view: NSView? { window?.contentView }
  var viewController: NSViewController? { window?.contentViewController }
  var messenger: FlutterBinaryMessenger { base.messenger }
  var textures: FlutterTextureRegistry { base.textures }
  var engineIdentifier: Int64 { base.engineIdentifier }
  func addMethodCallDelegate(_ delegate: FlutterPlugin, channel: FlutterMethodChannel) {
    base.addMethodCallDelegate(delegate, channel: channel)
  }
  func addApplicationDelegate(_ delegate: FlutterAppLifecycleDelegate) {
    base.addApplicationDelegate(delegate)
  }
  func register(_ factory: FlutterPlatformViewFactory, withId id: String) {
    base.register(factory, withId: id)
  }
  func publish(_ value: NSObject) { base.publish(value) }
  func valuePublished(byPlugin key: String) -> NSObject? { base.valuePublished(byPlugin: key) }
  func lookupKey(forAsset asset: String) -> String { base.lookupKey(forAsset: asset) }
  func lookupKey(forAsset asset: String, fromPackage package: String) -> String {
    base.lookupKey(forAsset: asset, fromPackage: package)
  }
}

@main
class AppDelegate: FlutterAppDelegate {
  // Presentor: the engine starts without a window, so Dart opens every window
  // through Flutter's windowing API. Base.lproj/MainMenu.xib has no window
  // for the same reason, which leaves MainFlutterWindow.swift unused. With
  // the stock runner the app runs in that one window. See runnerOpensWindows
  // in package:presentor.
  var engine: FlutterEngine?

  private let registered = NSHashTable<NSWindow>.weakObjects()

  @objc private func windowReady(_ notification: Notification) {
    guard let engine, let window = notification.object as? NSWindow,
          let controller = window.contentViewController,
          containsFlutter(controller) else { return }
    if !registered.contains(window) {
      registered.add(window)
      DesktopDropPlugin.register(with: WindowRegistrar(
        engine.registrar(forPlugin: "PresentorDrop"), window: window))
    }
    FileSelectorPlugin.register(with: WindowRegistrar(
      engine.registrar(forPlugin: "PresentorFiles"), window: window))
  }

  private func containsFlutter(_ controller: NSViewController) -> Bool {
    controller is FlutterViewController || controller.children.contains(where: containsFlutter)
  }

  private let closed = NSHashTable<NSWindow>.weakObjects()

  @objc private func windowClosing(_ notification: Notification) {
    guard let window = notification.object as? NSWindow else { return }
    closed.add(window)
    if mainFlutterWindow === window { mainFlutterWindow = nil }
  }

  private func presentationWindow(in app: NSApplication) -> NSWindow? {
    let windows = app.windows.filter { window in
      !closed.contains(window) && window.styleMask.contains(.titled)
        && window.contentViewController.map(containsFlutter) == true
    }
    return windows.first(where: { window in window === mainFlutterWindow })
      ?? windows.first(where: { window in window.isKeyWindow })
      ?? windows.first
  }

  @objc private func showInitialWindow(_ notification: Notification) {
    guard let window = presentationWindow(in: NSApp) else { return }
    NotificationCenter.default.removeObserver(self,
      name: NSApplication.didUpdateNotification, object: NSApp)
    mainFlutterWindow = window
    if !window.isVisible && !window.isMiniaturized && !NSApp.isHidden {
      window.makeKeyAndOrderFront(nil)
    }
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication, hasVisibleWindows visible: Bool
  ) -> Bool {
    guard !visible, let window = presentationWindow(in: sender) else { return true }
    mainFlutterWindow = window
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    return false
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    let engine = FlutterEngine(name: "project", project: nil)
    RegisterGeneratedPlugins(registry: engine)
    self.engine = engine
    NotificationCenter.default.addObserver(self, selector: #selector(windowReady),
      name: NSWindow.didBecomeKeyNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(windowClosing),
      name: NSWindow.willCloseNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(showInitialWindow),
      name: NSApplication.didUpdateNotification, object: NSApp)
    engine.run(withEntrypoint: nil)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
''',
  "windows/runner/main.cpp": '''
// Managed by Presentor: presentor create wrote this file so the presenter
// view can open a window of its own. See the README at the root of the
// talks folder.
#include <flutter/dart_project.h>
#include <flutter/flutter_engine.h>
#include <windows.h>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // Presentor: a talk with 3D (package:presentor_3d) draws with Flutter GPU.
  project.set_enable_flutter_gpu(true);

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // Presentor: the engine starts without a window, so Dart opens every window
  // through Flutter's windowing API. With the stock FlutterWindow here the
  // app runs in that one window. See runnerOpensWindows in package:presentor.
  auto const engine = std::make_shared<flutter::FlutterEngine>(project);
  RegisterPlugins(engine.get());
  engine->Run();

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
''',
  "macos/Runner/Base.lproj/MainMenu.xib": '''
<?xml version="1.0" encoding="UTF-8"?>
<!-- Managed by Presentor: presentor create wrote this file so the presenter view can open a window of its own. See the README at the root of the talks folder. -->
<document type="com.apple.InterfaceBuilder3.Cocoa.XIB" version="3.0" toolsVersion="14490.70" targetRuntime="MacOSX.Cocoa" propertyAccessControl="none" useAutolayout="YES" customObjectInstantitationMethod="direct">
    <dependencies>
        <deployment identifier="macosx"/>
        <plugIn identifier="com.apple.InterfaceBuilder.CocoaPlugin" version="14490.70"/>
        <capability name="documents saved in the Xcode 8 format" minToolsVersion="8.0"/>
    </dependencies>
    <objects>
        <customObject id="-2" userLabel="File's Owner" customClass="NSApplication">
            <connections>
                <outlet property="delegate" destination="Voe-Tx-rLC" id="GzC-gU-4Uq"/>
            </connections>
        </customObject>
        <customObject id="-1" userLabel="First Responder" customClass="FirstResponder"/>
        <customObject id="-3" userLabel="Application" customClass="NSObject"/>
        <customObject id="Voe-Tx-rLC" customClass="AppDelegate" customModule="Runner" customModuleProvider="target">
            <connections>
                <outlet property="applicationMenu" destination="uQy-DD-JDr" id="XBo-yE-nKs"/>
            </connections>
        </customObject>
        <customObject id="YLy-65-1bz" customClass="NSFontManager"/>
        <menu title="Main Menu" systemMenu="main" id="AYu-sK-qS6">
            <items>
                <menuItem title="APP_NAME" id="1Xt-HY-uBw">
                    <modifierMask key="keyEquivalentModifierMask"/>
                    <menu key="submenu" title="APP_NAME" systemMenu="apple" id="uQy-DD-JDr">
                        <items>
                            <menuItem title="About APP_NAME" id="5kV-Vb-QxS">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <connections>
                                    <action selector="orderFrontStandardAboutPanel:" target="-1" id="Exp-CZ-Vem"/>
                                </connections>
                            </menuItem>
                            <menuItem isSeparatorItem="YES" id="VOq-y0-SEH"/>
                            <menuItem title="Preferences…" keyEquivalent="," id="BOF-NM-1cW"/>
                            <menuItem isSeparatorItem="YES" id="wFC-TO-SCJ"/>
                            <menuItem title="Services" id="NMo-om-nkz">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <menu key="submenu" title="Services" systemMenu="services" id="hz9-B4-Xy5"/>
                            </menuItem>
                            <menuItem isSeparatorItem="YES" id="4je-JR-u6R"/>
                            <menuItem title="Hide APP_NAME" keyEquivalent="h" id="Olw-nP-bQN">
                                <connections>
                                    <action selector="hide:" target="-1" id="PnN-Uc-m68"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Hide Others" keyEquivalent="h" id="Vdr-fp-XzO">
                                <modifierMask key="keyEquivalentModifierMask" option="YES" command="YES"/>
                                <connections>
                                    <action selector="hideOtherApplications:" target="-1" id="VT4-aY-XCT"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Show All" id="Kd2-mp-pUS">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <connections>
                                    <action selector="unhideAllApplications:" target="-1" id="Dhg-Le-xox"/>
                                </connections>
                            </menuItem>
                            <menuItem isSeparatorItem="YES" id="kCx-OE-vgT"/>
                            <menuItem title="Quit APP_NAME" keyEquivalent="q" id="4sb-4s-VLi">
                                <connections>
                                    <action selector="terminate:" target="-1" id="Te7-pn-YzF"/>
                                </connections>
                            </menuItem>
                        </items>
                    </menu>
                </menuItem>
                <menuItem title="Edit" id="5QF-Oa-p0T">
                    <modifierMask key="keyEquivalentModifierMask"/>
                    <menu key="submenu" title="Edit" id="W48-6f-4Dl">
                        <items>
                            <menuItem title="Undo" keyEquivalent="z" id="dRJ-4n-Yzg">
                                <connections>
                                    <action selector="undo:" target="-1" id="M6e-cu-g7V"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Redo" keyEquivalent="Z" id="6dh-zS-Vam">
                                <connections>
                                    <action selector="redo:" target="-1" id="oIA-Rs-6OD"/>
                                </connections>
                            </menuItem>
                            <menuItem isSeparatorItem="YES" id="WRV-NI-Exz"/>
                            <menuItem title="Cut" keyEquivalent="x" id="uRl-iY-unG">
                                <connections>
                                    <action selector="cut:" target="-1" id="YJe-68-I9s"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Copy" keyEquivalent="c" id="x3v-GG-iWU">
                                <connections>
                                    <action selector="copy:" target="-1" id="G1f-GL-Joy"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Paste" keyEquivalent="v" id="gVA-U4-sdL">
                                <connections>
                                    <action selector="paste:" target="-1" id="UvS-8e-Qdg"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Paste and Match Style" keyEquivalent="V" id="WeT-3V-zwk">
                                <modifierMask key="keyEquivalentModifierMask" option="YES" command="YES"/>
                                <connections>
                                    <action selector="pasteAsPlainText:" target="-1" id="cEh-KX-wJQ"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Delete" id="pa3-QI-u2k">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <connections>
                                    <action selector="delete:" target="-1" id="0Mk-Ml-PaM"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Select All" keyEquivalent="a" id="Ruw-6m-B2m">
                                <connections>
                                    <action selector="selectAll:" target="-1" id="VNm-Mi-diN"/>
                                </connections>
                            </menuItem>
                            <menuItem isSeparatorItem="YES" id="uyl-h8-XO2"/>
                            <menuItem title="Find" id="4EN-yA-p0u">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <menu key="submenu" title="Find" id="1b7-l0-nxx">
                                    <items>
                                        <menuItem title="Find…" tag="1" keyEquivalent="f" id="Xz5-n4-O0W">
                                            <connections>
                                                <action selector="performFindPanelAction:" target="-1" id="cD7-Qs-BN4"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Find and Replace…" tag="12" keyEquivalent="f" id="YEy-JH-Tfz">
                                            <modifierMask key="keyEquivalentModifierMask" option="YES" command="YES"/>
                                            <connections>
                                                <action selector="performFindPanelAction:" target="-1" id="WD3-Gg-5AJ"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Find Next" tag="2" keyEquivalent="g" id="q09-fT-Sye">
                                            <connections>
                                                <action selector="performFindPanelAction:" target="-1" id="NDo-RZ-v9R"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Find Previous" tag="3" keyEquivalent="G" id="OwM-mh-QMV">
                                            <connections>
                                                <action selector="performFindPanelAction:" target="-1" id="HOh-sY-3ay"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Use Selection for Find" tag="7" keyEquivalent="e" id="buJ-ug-pKt">
                                            <connections>
                                                <action selector="performFindPanelAction:" target="-1" id="U76-nv-p5D"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Jump to Selection" keyEquivalent="j" id="S0p-oC-mLd">
                                            <connections>
                                                <action selector="centerSelectionInVisibleArea:" target="-1" id="IOG-6D-g5B"/>
                                            </connections>
                                        </menuItem>
                                    </items>
                                </menu>
                            </menuItem>
                            <menuItem title="Spelling and Grammar" id="Dv1-io-Yv7">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <menu key="submenu" title="Spelling" id="3IN-sU-3Bg">
                                    <items>
                                        <menuItem title="Show Spelling and Grammar" keyEquivalent=":" id="HFo-cy-zxI">
                                            <connections>
                                                <action selector="showGuessPanel:" target="-1" id="vFj-Ks-hy3"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Check Document Now" keyEquivalent=";" id="hz2-CU-CR7">
                                            <connections>
                                                <action selector="checkSpelling:" target="-1" id="fz7-VC-reM"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem isSeparatorItem="YES" id="bNw-od-mp5"/>
                                        <menuItem title="Check Spelling While Typing" id="rbD-Rh-wIN">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleContinuousSpellChecking:" target="-1" id="7w6-Qz-0kB"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Check Grammar With Spelling" id="mK6-2p-4JG">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleGrammarChecking:" target="-1" id="muD-Qn-j4w"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Correct Spelling Automatically" id="78Y-hA-62v">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleAutomaticSpellingCorrection:" target="-1" id="2lM-Qi-WAP"/>
                                            </connections>
                                        </menuItem>
                                    </items>
                                </menu>
                            </menuItem>
                            <menuItem title="Substitutions" id="9ic-FL-obx">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <menu key="submenu" title="Substitutions" id="FeM-D8-WVr">
                                    <items>
                                        <menuItem title="Show Substitutions" id="z6F-FW-3nz">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="orderFrontSubstitutionsPanel:" target="-1" id="oku-mr-iSq"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem isSeparatorItem="YES" id="gPx-C9-uUO"/>
                                        <menuItem title="Smart Copy/Paste" id="9yt-4B-nSM">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleSmartInsertDelete:" target="-1" id="3IJ-Se-DZD"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Smart Quotes" id="hQb-2v-fYv">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleAutomaticQuoteSubstitution:" target="-1" id="ptq-xd-QOA"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Smart Dashes" id="rgM-f4-ycn">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleAutomaticDashSubstitution:" target="-1" id="oCt-pO-9gS"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Smart Links" id="cwL-P1-jid">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleAutomaticLinkDetection:" target="-1" id="Gip-E3-Fov"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Data Detectors" id="tRr-pd-1PS">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleAutomaticDataDetection:" target="-1" id="R1I-Nq-Kbl"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Text Replacement" id="HFQ-gK-NFA">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="toggleAutomaticTextReplacement:" target="-1" id="DvP-Fe-Py6"/>
                                            </connections>
                                        </menuItem>
                                    </items>
                                </menu>
                            </menuItem>
                            <menuItem title="Transformations" id="2oI-Rn-ZJC">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <menu key="submenu" title="Transformations" id="c8a-y6-VQd">
                                    <items>
                                        <menuItem title="Make Upper Case" id="vmV-6d-7jI">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="uppercaseWord:" target="-1" id="sPh-Tk-edu"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Make Lower Case" id="d9M-CD-aMd">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="lowercaseWord:" target="-1" id="iUZ-b5-hil"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Capitalize" id="UEZ-Bs-lqG">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="capitalizeWord:" target="-1" id="26H-TL-nsh"/>
                                            </connections>
                                        </menuItem>
                                    </items>
                                </menu>
                            </menuItem>
                            <menuItem title="Speech" id="xrE-MZ-jX0">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <menu key="submenu" title="Speech" id="3rS-ZA-NoH">
                                    <items>
                                        <menuItem title="Start Speaking" id="Ynk-f8-cLZ">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="startSpeaking:" target="-1" id="654-Ng-kyl"/>
                                            </connections>
                                        </menuItem>
                                        <menuItem title="Stop Speaking" id="Oyz-dy-DGm">
                                            <modifierMask key="keyEquivalentModifierMask"/>
                                            <connections>
                                                <action selector="stopSpeaking:" target="-1" id="dX8-6p-jy9"/>
                                            </connections>
                                        </menuItem>
                                    </items>
                                </menu>
                            </menuItem>
                        </items>
                    </menu>
                </menuItem>
                <menuItem title="View" id="H8h-7b-M4v">
                    <modifierMask key="keyEquivalentModifierMask"/>
                    <menu key="submenu" title="View" id="HyV-fh-RgO">
                        <items>
                            <menuItem title="Enter Full Screen" keyEquivalent="f" id="4J7-dP-txa">
                                <modifierMask key="keyEquivalentModifierMask" control="YES" command="YES"/>
                                <connections>
                                    <action selector="toggleFullScreen:" target="-1" id="dU3-MA-1Rq"/>
                                </connections>
                            </menuItem>
                        </items>
                    </menu>
                </menuItem>
                <menuItem title="Window" id="aUF-d1-5bR">
                    <modifierMask key="keyEquivalentModifierMask"/>
                    <menu key="submenu" title="Window" systemMenu="window" id="Td7-aD-5lo">
                        <items>
                            <menuItem title="Minimize" keyEquivalent="m" id="OY7-WF-poV">
                                <connections>
                                    <action selector="performMiniaturize:" target="-1" id="VwT-WD-YPe"/>
                                </connections>
                            </menuItem>
                            <menuItem title="Zoom" id="R4o-n2-Eq4">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <connections>
                                    <action selector="performZoom:" target="-1" id="DIl-cC-cCs"/>
                                </connections>
                            </menuItem>
                            <menuItem isSeparatorItem="YES" id="eu3-7i-yIM"/>
                            <menuItem title="Bring All to Front" id="LE2-aR-0XJ">
                                <modifierMask key="keyEquivalentModifierMask"/>
                                <connections>
                                    <action selector="arrangeInFront:" target="-1" id="DRN-fu-gQh"/>
                                </connections>
                            </menuItem>
                        </items>
                    </menu>
                </menuItem>
                <menuItem title="Help" id="EPT-qC-fAb">
                    <modifierMask key="keyEquivalentModifierMask"/>
                    <menu key="submenu" title="Help" systemMenu="help" id="rJ0-wn-3NY"/>
                </menuItem>
            </items>
            <point key="canvasLocation" x="142" y="-258"/>
        </menu>
    </objects>
</document>
''',
  "macos/Runner/DebugProfile.entitlements": '''
<?xml version="1.0" encoding="UTF-8"?>
<!-- Managed by Presentor: presentor create wrote this file so the presenter view can open a window of its own. See the README at the root of the talks folder. -->
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<!-- Debug builds record rehearsals in the talk folders. -->
	<key>com.apple.security.app-sandbox</key>
	<false/>
	<key>com.apple.security.device.audio-input</key>
	<true/>
	<key>com.apple.security.files.downloads.read-write</key>
	<true/>
	<key>com.apple.security.network.client</key>
	<true/>
	<key>com.apple.security.cs.allow-jit</key>
	<true/>
	<key>com.apple.security.network.server</key>
	<true/>
</dict>
</plist>
''',
  "macos/Runner/Info.plist": r'''
<?xml version="1.0" encoding="UTF-8"?>
<!-- Managed by Presentor: presentor create wrote this file so the studio can record a voice take with the microphone. See the README at the root of the talks folder. -->
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>$(DEVELOPMENT_LANGUAGE)</string>
	<key>CFBundleExecutable</key>
	<string>$(EXECUTABLE_NAME)</string>
	<key>CFBundleIconFile</key>
	<string></string>
	<key>CFBundleIdentifier</key>
	<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>$(PRODUCT_NAME)</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$(FLUTTER_BUILD_NAME)</string>
	<key>CFBundleVersion</key>
	<string>$(FLUTTER_BUILD_NUMBER)</string>
	<key>FLTEnableFlutterGPU</key>
	<true/>
	<key>LSMinimumSystemVersion</key>
	<string>$(MACOSX_DEPLOYMENT_TARGET)</string>
	<key>NSHumanReadableCopyright</key>
	<string>$(PRODUCT_COPYRIGHT)</string>
	<key>NSMicrophoneUsageDescription</key>
	<string>The studio records a voice take for a stage of the talk.</string>
	<key>NSMainNibFile</key>
	<string>MainMenu</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
''',
  "macos/Runner/Release.entitlements": '''
<?xml version="1.0" encoding="UTF-8"?>
<!-- Managed by Presentor: presentor create wrote this file so the presenter view can open a window of its own. See the README at the root of the talks folder. -->
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<false/>
	<key>com.apple.security.device.audio-input</key>
	<true/>
	<key>com.apple.security.files.downloads.read-write</key>
	<true/>
	<key>com.apple.security.network.client</key>
	<true/>
</dict>
</plist>
''',
  "web/index.html": r'''
<!DOCTYPE html>
<!-- Managed by Presentor: the page that opens a talk on the web. -->
<html>
<head>
  <base href="$FLUTTER_BASE_HREF">
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">
  <title>Presentor</title>
  <meta name="description" content="Talks made with Presentor.">
  <meta name="theme-color" content="#f7f9fc" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#11151c" media="(prefers-color-scheme: dark)">
  <meta name="mobile-web-app-capable" content="yes">
  <meta name="apple-mobile-web-app-capable" content="yes">
  <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
  <meta name="apple-mobile-web-app-title" content="Presentor">
  <link rel="apple-touch-icon" href="icons/Icon-192.png">
  <link rel="icon" type="image/png" href="favicon.png">
  <link rel="manifest" href="manifest.json">
  <style id="colors">
    :root { --paper: #f7f9fc; --ink: #1c2430; --accent: #2f6fde; }
    @media (prefers-color-scheme: dark) {
      :root { --paper: #11151c; --ink: #e8edf5; --accent: #7fb0ff; }
    }
  </style>
  <style>
    html, body { height: 100%; margin: 0; background: var(--paper); }
    #opening {
      position: fixed; inset: 0; display: flex; flex-direction: column;
      align-items: center; justify-content: center; gap: 28px; padding: 32px;
      box-sizing: border-box; text-align: center; color: var(--ink);
      font: 400 16px/1.5 system-ui, sans-serif; transition: opacity 250ms;
    }
    #opening[hidden] { display: none; }
    #opening h1 {
      margin: 0; max-width: 24em; font-weight: 600; line-height: 1.2;
      font-size: clamp(22px, 4vw, 40px); text-wrap: balance;
    }
    #opening .bar {
      width: min(280px, 70vw); height: 4px; border-radius: 2px;
      overflow: hidden; position: relative;
    }
    #opening .bar::before {
      content: ""; position: absolute; inset: 0; background: var(--ink);
      opacity: 0.15;
    }
    #opening .bar div {
      position: absolute; inset: 0; border-radius: 2px;
      background: var(--accent); transform-origin: left;
      transform: scaleX(0); transition: transform 400ms ease-out;
    }
    #opening p { margin: 0; max-width: 28em; }
    #opening button {
      font: inherit; font-weight: 600; min-height: 48px; padding: 0 24px;
      border: 0; border-radius: 24px; cursor: pointer;
      background: var(--accent); color: var(--paper);
    }
    #opening button:focus-visible {
      outline: 3px solid var(--ink); outline-offset: 3px;
    }
    @media (prefers-reduced-motion: reduce) {
      #opening, #opening .bar div { transition: none; }
    }
  </style>
</head>
<body>
  <div id="opening">
    <h1></h1>
    <div class="bar" role="progressbar" aria-label="Opening" aria-valuemin="0" aria-valuemax="100"><div></div></div>
    <p role="status" hidden></p>
    <button type="button" hidden>Try again</button>
  </div>
  <noscript>This talk needs JavaScript. Turn it on and reload the page.</noscript>
  <script>
    (() => {
      const opening = document.getElementById("opening");
      const bar = opening.querySelector(".bar");
      const message = opening.querySelector("p");
      const again = opening.querySelector("button");
      const load = window.fetch;
      const slow = 20000;
      let shown = 0;
      let waiting;

      opening.querySelector("h1").textContent = document.title;
      again.addEventListener("click", () => location.reload());

      const tell = (text) => {
        message.textContent = text;
        message.hidden = again.hidden = false;
      };
      const show = (share) => {
        if (share <= shown) return;
        shown = Math.min(share, 1);
        bar.firstElementChild.style.transform = `scaleX(${shown})`;
        bar.setAttribute("aria-valuenow", Math.round(shown * 100));
        message.hidden = again.hidden = true;
        clearTimeout(waiting);
        waiting = setTimeout(
          () => tell("This takes longer than usual. The connection may be slow."),
          slow,
        );
      };
      const fail = () => {
        clearTimeout(waiting);
        bar.hidden = true;
        tell("This talk could not be opened. Check the connection and try again.");
      };
      const onError = (event) => {
        const target = event.target;
        if (target === window || target.tagName === "SCRIPT") fail();
      };

      window.fetch = async (input, options) => {
        const response = await load(input, options);
        const address = new URL(input.url ?? input, document.baseURI).pathname;
        if (!response.ok || !address.endsWith(".wasm")) return response;
        const size = Number(response.headers.get("content-length"));
        if (!size || !response.body || !window.TransformStream) return response;
        const packed = response.headers.has("content-encoding");
        const total = packed ? size * 2.6 : size;
        let read = 0;
        const counted = response.body.pipeThrough(new TransformStream({
          transform(chunk, controller) {
            read += chunk.byteLength;
            show(0.35 + 0.5 * Math.min(read / total, 1));
            controller.enqueue(chunk);
          },
        }));
        return new Response(counted, response);
      };
      new PerformanceObserver((list) => {
        for (const { name } of list.getEntries()) {
          if (name.endsWith("/main.dart.js")) show(0.35);
        }
      }).observe({ type: "resource", buffered: true });

      window.addEventListener("error", onError, true);
      window.addEventListener("unhandledrejection", fail);
      window.addEventListener("flutter-first-frame", () => {
        show(1);
        clearTimeout(waiting);
        window.fetch = load;
        window.removeEventListener("error", onError, true);
        window.removeEventListener("unhandledrejection", fail);
        opening.style.opacity = 0;
        opening.style.pointerEvents = "none";
        setTimeout(() => opening.remove(), 300);
      }, { once: true });
      show(0.08);
    })();
  </script>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
''',
};

/// The sha256 of the runner files `flutter create` makes, by their path in
/// the launcher, for the files of [runnerFiles] Presentor started to manage
/// later: a file that still holds Flutter's own counts as untouched, so an
/// upgrade replaces it instead of asking for a merge.
const stockRunnerFiles = <String, String>{
  "linux/runner/my_application.cc":
      "4d971a9534ae3e81128f4130b44cede1876f297699b5c9f8e5183b0f804b6a49",
  "macos/Runner/Info.plist":
      "f253e89c512b3a9a81bc5cdd7a14bf932470f835f261654a808ea4549cd94aad",
  "web/index.html":
      "e16981e75e105408a8af1c10dd6098bd3a4362cad37075e7a08bfff3f5dd7065",
};
