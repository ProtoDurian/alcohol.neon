import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Required by flutter_local_notifications on iOS to present/handle notifications.
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    RevenueCatTestStore.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NeonLiveActivity") {
      LiveActivityBridge.register(messenger: registrar.messenger())
    }
    // Whether Google's sheet can open: GoogleSignIn throws an Objective-C
    // exception, which crashes the app, when Info.plist lacks GIDClientID or
    // its reversed URL scheme (a bad stamp once shipped both empty).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NeonGoogleSetup") {
      FlutterMethodChannel(name: "neon/google", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "ready" else {
            result(FlutterMethodNotImplemented)
            return
          }
          let info = Bundle.main.infoDictionary ?? [:]
          let client = (info["GIDClientID"] as? String) ?? ""
          let schemes = ((info["CFBundleURLTypes"] as? [[String: Any]]) ?? [])
            .flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] }
          let reversed = client.split(separator: ".").reversed().joined(separator: ".")
          result(!client.isEmpty && schemes.contains(reversed))
        }
    }
    // The perfect-week wing beats: a light impact at a chosen intensity,
    // which Flutter's HapticFeedback can't set.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NeonHaptics") {
      let light = UIImpactFeedbackGenerator(style: .light)
      FlutterMethodChannel(name: "neon/haptics", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "tap", let strength = call.arguments as? Double else {
            result(FlutterMethodNotImplemented)
            return
          }
          light.impactOccurred(intensity: CGFloat(max(0, min(1, strength))))
          light.prepare()
          result(nil)
        }
    }
    // An invite tapped before install: argon's "Get the app" copied the invite
    // link. Checks for a web link without telling the user, and reads it (iOS
    // asks to allow the paste) only when one is there. Asked once, on the first
    // launch (InviteHandoff in Dart). Answers {link} or nil.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NeonInviteHandoff") {
      FlutterMethodChannel(name: "neon/invite_handoff", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "find" else {
            result(FlutterMethodNotImplemented)
            return
          }
          UIPasteboard.general.detectPatterns(for: [.probableWebURL]) { found in
            guard case .success(let patterns) = found, patterns.contains(.probableWebURL) else {
              DispatchQueue.main.async { result(nil) }
              return
            }
            DispatchQueue.main.async {
              if let link = UIPasteboard.general.string {
                result(["link": link])
              } else {
                result(nil)
              }
            }
          }
        }
    }
    // Removes widget keys from the App Group. home_widget can't: it stores a
    // null as NSNull, which UserDefaults rejects by crashing the app.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NeonWidgetStore") {
      FlutterMethodChannel(name: "neon/widget_store", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "remove",
                let args = call.arguments as? [String: Any],
                let group = args["group"] as? String,
                let keys = args["keys"] as? [String] else {
            result(FlutterMethodNotImplemented)
            return
          }
          let defaults = UserDefaults(suiteName: group)
          keys.forEach { defaults?.removeObject(forKey: $0) }
          result(nil)
        }
    }
  }
}
