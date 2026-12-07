import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var secureClipboardChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerSecureClipboardChannel(with: engineBridge.applicationRegistrar.messenger())
  }

  private func registerSecureClipboardChannel(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.neopass/secure_clipboard",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "write":
        guard
          let args = call.arguments as? [String: Any],
          let text = args["text"] as? String
        else {
          result(
            FlutterError(
              code: "INVALID_ARGUMENTS",
              message: "Missing clipboard text",
              details: nil
            )
          )
          return
        }
        let sensitive = (args["sensitive"] as? Bool) ?? false
        let clearAfterSeconds = args["clearAfterSeconds"] as? Int
        let pasteboard = UIPasteboard.general
        if sensitive {
          var options: [UIPasteboard.OptionsKey: Any] = [.localOnly: true]
          var nativeAutoClear = false
          if let secs = clearAfterSeconds, secs > 0 {
            options[.expirationDate] = Date().addingTimeInterval(TimeInterval(secs))
            nativeAutoClear = true
          }
          pasteboard.setItems([["public.utf8-plain-text": text]], options: options)
          result([
            "token": String(pasteboard.changeCount),
            "markedSensitive": true,
            "nativeAutoClear": nativeAutoClear,
          ])
        } else {
          pasteboard.string = text
          result([
            "token": String(pasteboard.changeCount),
            "markedSensitive": false,
            "nativeAutoClear": false,
          ])
        }
      case "clearIfMatches":
        let args = call.arguments as? [String: Any]
        guard
          let tokenString = args?["token"] as? String,
          let expectedCount = Int(tokenString)
        else {
          result(false)
          return
        }
        let pasteboard = UIPasteboard.general
        if pasteboard.changeCount == expectedCount {
          pasteboard.items = []
          result(true)
        } else {
          result(false)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.secureClipboardChannel = channel
  }
}
