import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var appUpdaterChannel: FlutterMethodChannel?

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

    super.awakeFromNib()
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
