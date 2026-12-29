import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var titleBarHeight = 0.0

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let background = NSColor(srgbRed: 14 / 255, green: 14 / 255, blue: 18 / 255, alpha: 1)
    flutterViewController.backgroundColor = background
    self.contentViewController = flutterViewController

    // The app fills the window, behind a title bar that only has its buttons.
    self.backgroundColor = background
    self.appearance = NSAppearance(named: .darkAqua)
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.setContentSize(NSSize(width: 1100, height: 760))
    self.contentMinSize = NSSize(width: 420, height: 600)
    self.center()
    self.setFrameAutosaveName("Main")
    self.collectionBehavior.insert(.fullScreenPrimary)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "idlix/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch (call.method, call.arguments as? Bool) {
      case ("titleBar", _):
        return result(self.styleMask.contains(.fullScreen) ? 0 : self.titleBarHeight)
      case ("setFullscreen", let on?):
        if self.styleMask.contains(.fullScreen) != on { self.toggleFullScreen(nil) }
      case ("showButtons", let on?):
        for button in [ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
          self.standardWindowButton(button)?.isHidden = !on
        }
      default:
        return result(FlutterMethodNotImplemented)
      }
      result(nil)
    }

    self.titleBarHeight = self.frame.height - self.contentLayoutRect.height
    for (change, height) in [
      (NSWindow.willEnterFullScreenNotification, 0),
      (NSWindow.willExitFullScreenNotification, self.titleBarHeight),
    ] {
      NotificationCenter.default.addObserver(forName: change, object: self, queue: .main) { _ in
        channel.invokeMethod("titleBar", arguments: height)
      }
    }

    super.awakeFromNib()
  }
}
