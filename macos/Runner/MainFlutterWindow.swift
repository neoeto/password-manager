import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var appUpdaterChannel: FlutterMethodChannel?
  private var secureClipboardChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    self.title = "NeoPass"
    self.minSize = NSSize(width: 420, height: 560)
    self.setContentSize(NSSize(width: 1120, height: 720))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerAppUpdaterChannel(with: flutterViewController)
    registerSecureClipboardChannel(with: flutterViewController)

    super.awakeFromNib()
  }

  private func registerSecureClipboardChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.neopass/secure_clipboard",
      binaryMessenger: controller.engine.binaryMessenger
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
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        if sensitive {
          item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
          item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        }
        let wrote = pasteboard.writeObjects([item])
        if !wrote {
          pasteboard.setString(text, forType: .string)
        }
        result([
          "token": String(pasteboard.changeCount),
          "markedSensitive": sensitive && wrote,
          "nativeAutoClear": false,
        ])
      case "clearIfMatches":
        let args = call.arguments as? [String: Any]
        guard
          let tokenString = args?["token"] as? String,
          let expectedCount = Int(tokenString)
        else {
          result(false)
          return
        }
        let pasteboard = NSPasteboard.general
        if pasteboard.changeCount == expectedCount {
          pasteboard.clearContents()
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

  private func registerAppUpdaterChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.neopass/macos_app_updater",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { call, result in
      guard
        let args = call.arguments as? [String: Any],
        let rawPath = args["path"] as? String,
        !rawPath.isEmpty
      else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing file path", details: nil))
        return
      }

      let fileURL = URL(fileURLWithPath: rawPath).standardizedFileURL.resolvingSymlinksInPath()
      guard
        fileURL.pathComponents.contains("neopass_updates"),
        FileManager.default.fileExists(atPath: fileURL.path)
      else {
        result(FlutterError(code: "INVALID_PATH", message: "Update package does not exist in update cache", details: nil))
        return
      }

      switch call.method {
      case "openFile":
        let opened = NSWorkspace.shared.open(fileURL)
        result(opened)
      case "revealInFinder":
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.appUpdaterChannel = channel
  }
}
