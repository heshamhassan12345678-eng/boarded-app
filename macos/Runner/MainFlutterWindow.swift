import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    // Fill the whole screen; the app has its own Exit button.
    self.collectionBehavior.insert(.fullScreenPrimary)
    DispatchQueue.main.async { [weak self] in
      guard let window = self, !window.styleMask.contains(.fullScreen) else { return }
      window.toggleFullScreen(nil)
    }
  }
}
