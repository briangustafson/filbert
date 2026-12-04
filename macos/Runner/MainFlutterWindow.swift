import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// Menu commands handled in Dart (`menuChannel` in lib/app/app.dart).
  static var menuChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // m3-design §3.2: opens at 1200 × 800, centred; no smaller than 800 × 600.
    self.contentMinSize = NSSize(width: 800, height: 600)
    self.setContentSize(NSSize(width: 1200, height: 800))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    MainFlutterWindow.menuChannel = FlutterMethodChannel(
      name: "filbert/menu",
      binaryMessenger: flutterViewController.engine.binaryMessenger)

    let clipboard = FlutterMethodChannel(
      name: "filbert/clipboard",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    clipboard.setMethodCallHandler { call, result in
      guard call.method == "copyFiles",
        let paths = call.arguments as? [String]
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(MainFlutterWindow.copy(paths: paths))
    }

    super.awakeFromNib()
  }

  /// Open Claude (m4-design §5.3): the photos as files on the clipboard,
  /// so one paste in the browser attaches them all.
  static func copy(paths: [String]) -> Bool {
    let board = NSPasteboard.general
    board.clearContents()
    return board.writeObjects(paths.map { URL(fileURLWithPath: $0) as NSURL })
  }
}
