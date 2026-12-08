import Cocoa
import FlutterMacOS
import UserNotifications

class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  private var attentionChannel: FlutterMethodChannel?
  private var windowChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let project = FlutterDartProject()
    // Pass launch arguments (e.g. a folder path) through to Dart's main().
    project.dartEntrypointArguments = Array(CommandLine.arguments.dropFirst())
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 640, height: 360)

    // Temae draws its own title area (the washi room), so the title bar is
    // transparent and the content runs under the traffic lights.
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.styleMask.insert(.fullSizeContentView)
    self.isOpaque = true
    self.backgroundColor = NSColor(srgbRed: 0xEB / 255, green: 0xE5 / 255, blue: 0xD8 / 255, alpha: 1)

    RegisterGeneratedPlugins(registry: flutterViewController)
    setUpAttention(flutterViewController)
    setUpWindowChannel(flutterViewController)

    super.awakeFromNib()
  }

  // MARK: - Window dragging from Temae's own title area

  private func setUpWindowChannel(_ controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "dev.ikeyu.temae/window",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "startDrag":
        if let event = NSApp.currentEvent ?? self?.currentEvent {
          self?.performDrag(with: event)
        }
        result(nil)
      case "zoom":
        self?.zoom(nil)
        result(nil)
      case "toggleFullScreen":
        self?.toggleFullScreen(nil)
        result(nil)
      case "close":
        result(nil)
        DispatchQueue.main.async { self?.performClose(nil) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    windowChannel = channel
  }

  // MARK: - Attention (AI CLIs waiting for you)

  private func setUpAttention(_ controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "dev.ikeyu.temae/attention",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "notify":
        if let args = call.arguments as? [String: Any] {
          self?.notify(args)
        }
        result(nil)
      case "setBadge":
        let count = call.arguments as? Int ?? 0
        NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    attentionChannel = channel
    UNUserNotificationCenter.current().delegate = self
  }

  /// Posts a notification only while Temae is in the background: when you
  /// are looking at Temae, the lantern in the pane is enough.
  private func notify(_ args: [String: Any]) {
    guard !NSApp.isActive else { return }
    let sound = args["sound"] as? Bool ?? false
    if sound {
      // "Bottle" is a soft, hollow knock, close to a 鹿威し.
      NSSound(named: "Bottle")?.play()
    }
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert]) { granted, _ in
      guard granted else { return }
      let content = UNMutableNotificationContent()
      content.title = args["title"] as? String ?? "Temae"
      content.body = args["body"] as? String ?? ""
      content.userInfo = ["paneId": args["paneId"] as? String ?? ""]
      let request = UNNotificationRequest(
        identifier: "temae-\(args["paneId"] as? String ?? "")",
        content: content, trigger: nil)
      center.add(request)
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let paneId = response.notification.request.content.userInfo["paneId"] as? String
    DispatchQueue.main.async { [weak self] in
      NSApp.activate(ignoringOtherApps: true)
      self?.makeKeyAndOrderFront(nil)
      if let paneId = paneId, !paneId.isEmpty {
        self?.attentionChannel?.invokeMethod("focusPane", arguments: paneId)
      }
    }
    completionHandler()
  }
}
