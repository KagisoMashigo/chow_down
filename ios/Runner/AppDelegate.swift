import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var channel: FlutterMethodChannel?

  /// A document opened before the app was ready for it.
  private var waiting: [String: String]?
  private var listening = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets a kitchen timer be heard while the app is open.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "chow_down/platform",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      // Only asks whether there is a link. Reading it needs the person's say-so.
      case "clipboardHasLink": result(UIPasteboard.general.hasURLs)
      case "takeShared":
        result(self?.waiting)
        self?.waiting = nil
        self?.listening = true
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  /// "Open in Chow Down", from Files, Mail or a share sheet. iOS has already made a copy.
  func open(document url: URL) {
    let file = ["path": url.path, "name": url.lastPathComponent]
    if listening {
      channel?.invokeMethod("shared", arguments: file)
    } else {
      waiting = file
    }
  }
}
