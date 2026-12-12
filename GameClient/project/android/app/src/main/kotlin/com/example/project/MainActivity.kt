package com.example.project

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(WebViewFocusPlugin())
    }
}

private class WebViewFocusPlugin : FlutterPlugin {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "sakura_game/webview_focus").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "requestFocus") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val identifier = call.arguments as? Number
                val view = identifier?.let {
                    WebViewFlutterAndroidExternalApi.getWebView(binding, it.toLong())
                }
                if (view?.isAttachedToWindow == true) {
                    view.isFocusableInTouchMode = true
                    result.success(view.requestFocus())
                } else {
                    result.success(false)
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }
}
