import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Wide enough for the side-by-side layouts (list and detail), and no
    // smaller than a tablet, so the phone-sized panes never squeeze.
    self.title = "Salescheck"
    // No system title bar: the app draws to the top edge in its own colors,
    // and the window buttons sit over the sidebar, above Home (the sidebar
    // leaves room for them, see MacWindowInset).
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    // An empty unified toolbar makes the title area taller (52 points), and
    // macOS centres the window buttons in it: about the same space to their
    // left, right and top within the 92-point sidebar.
    if #available(macOS 11.0, *) {
      let toolbar = NSToolbar(identifier: "main")
      toolbar.showsBaselineSeparator = false
      self.toolbar = toolbar
      self.toolbarStyle = .unified
    }
    self.contentMinSize = NSSize(width: 900, height: 600)
    let size = NSSize(width: 1180, height: 740)
    if let screen = NSScreen.main?.visibleFrame {
      let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2)
      self.setFrame(NSRect(origin: origin, size: size), display: true)
    } else {
      self.setContentSize(size)
    }

    // The app asks to move the window when a drag starts on a page header
    // or the top of the sidebar (MacWindowDrag): there is no title bar.
    FlutterMethodChannel(
      name: "salescheck/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setMethodCallHandler { [weak self] call, result in
      if call.method == "startDrag", let event = NSApp.currentEvent {
        self?.performDrag(with: event)
      }
      result(nil)
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
