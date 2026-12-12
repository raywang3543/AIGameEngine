import Cocoa
import FlutterMacOS
import webview_flutter_wkwebview

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    appearance = NSAppearance(named: .darkAqua)
    titlebarAppearsTransparent = true
    backgroundColor = NSColor(srgbRed: 7.0 / 255, green: 16.0 / 255, blue: 36.0 / 255, alpha: 1)

    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let focusChannel = FlutterMethodChannel(
      name: "sakura_game/webview_focus",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    focusChannel.setMethodCallHandler { [weak flutterViewController] call, result in
      guard call.method == "requestFocus" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let registry = flutterViewController,
        let identifier = call.arguments as? Int64,
        let view = FWFWebViewFlutterWKWebViewExternalAPI.webView(
          forIdentifier: identifier, withPluginRegistry: registry
        ),
        let window = view.window
      else {
        result(false)
        return
      }
      result(window.makeFirstResponder(view) && window.firstResponder === view)
    }

    super.awakeFromNib()
  }
}
