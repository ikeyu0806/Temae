import Cocoa
import FlutterMacOS
import UserNotifications

class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  private var attentionChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let project = FlutterDartProject()
    // Pass launch arguments (e.g. a folder path) through to Dart's main().
    project.dartEntrypointArguments = Array(CommandLine.arguments.dropFirst())
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 520, height: 320)

    RegisterGeneratedPlugins(registry: flutterViewController)
    setUpAttention(flutterViewController)

    super.awakeFromNib()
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
