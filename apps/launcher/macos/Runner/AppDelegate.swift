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
