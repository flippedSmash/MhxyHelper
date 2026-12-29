import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var windowMode: WindowModeBridge?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let windowMode = WindowModeBridge()
    windowMode.attach(messenger: flutterViewController.engine.binaryMessenger, window: self)
    self.windowMode = windowMode

    super.awakeFromNib()
  }
}
