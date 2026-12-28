import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.setContentSize(NSSize(width: 1100, height: 760))
    self.contentMinSize = NSSize(width: 420, height: 600)
    self.center()
    self.setFrameAutosaveName("Main")
    self.collectionBehavior.insert(.fullScreenPrimary)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // The player's own fullscreen button.
    let channel = FlutterMethodChannel(
      name: "idlix/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setFullscreen", let on = call.arguments as? Bool, let self else {
        return result(FlutterMethodNotImplemented)
      }
      if self.styleMask.contains(.fullScreen) != on { self.toggleFullScreen(nil) }
      result(nil)
    }

    super.awakeFromNib()
  }
}
