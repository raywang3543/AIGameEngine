import Flutter
import UIKit
import webview_flutter_wkwebview

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SakuraWebViewFocus")
    else { return }

    let focusChannel = FlutterMethodChannel(
      name: "sakura_game/webview_focus", binaryMessenger: registrar.messenger()
    )
    focusChannel.setMethodCallHandler { call, result in
      guard call.method == "requestFocus" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let identifier = call.arguments as? Int64,
        let view = FWFWebViewFlutterWKWebViewExternalAPI.webView(
          forIdentifier: identifier, withPluginRegistrar: registrar
        ),
        view.window != nil
      else {
        result(false)
        return
      }
      result(view.becomeFirstResponder())
    }
  }
}
