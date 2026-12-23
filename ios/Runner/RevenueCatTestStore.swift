import Flutter
import PurchasesHybridCommon
import RevenueCat
import purchases_flutter

/// Pichu uses RevenueCat's Test Store key (test_…), also on TestFlight.
/// RevenueCat ends a Release build that uses one, unless the configuration
/// sets forceAllowTestStoreInReleaseBuilds, which purchases_flutter can't
/// pass. Every landscape ships the same raichu-compiled binary (CD stamps it
/// per landscape), so the choice has to happen at runtime: on pichu's bundle
/// ID, a setup with a test_ key runs here, as purchases_flutter 11.0.7 does it
/// but with that setting; every other call goes to the plugin. Pichu's bundle
/// ID never goes to the App Store; pikachu and raichu keep the check.
///
/// When https://github.com/RevenueCat/purchases-flutter/pull/1923 ships,
/// delete this and set PurchasesConfiguration.forceAllowTestStoreInReleaseBuilds
/// for pichu in Dart instead.
enum RevenueCatTestStore {
  private static let pichu = "cloud.durian.pichu.alcohol.neon.app"
  private static let channelName = "purchases_flutter"

  /// Call after GeneratedPluginRegistrant: the handler set here replaces the
  /// plugin's on the same channel.
  static func register(with registry: FlutterPluginRegistry) {
    guard Bundle.main.bundleIdentifier == pichu,
          let registrar = registry.registrar(forPlugin: "NeonRevenueCatTestStore") else { return }
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    // The plugin keeps its channel and registrar in private properties; its
    // registerWithRegistrar: sets the same two.
    let plugin = PurchasesFlutterPlugin()
    plugin.setValue(channel, forKey: "channel")
    plugin.setValue(registrar, forKey: "registrar")

    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      guard call.method == "setupPurchases",
            let apiKey = args["apiKey"] as? String, apiKey.hasPrefix("test_") else {
        (plugin as FlutterPlugin).handle?(call, result: result)
        return
      }
      let purchases = Purchases.configure(
        apiKey: apiKey,
        appUserID: args["appUserId"] as? String,
        purchasesAreCompletedBy: args["purchasesAreCompletedBy"] as? String,
        userDefaultsSuiteName: args["userDefaultsSuiteName"] as? String,
        platformFlavor: "flutter",
        platformFlavorVersion: "11.0.7",
        storeKitVersion: args["storeKitVersion"] as? String ?? "DEFAULT",
        dangerousSettings: DangerousSettings(
          autoSyncPurchases: true, forceAllowTestStoreInReleaseBuilds: true),
        shouldShowInAppMessagesAutomatically:
          args["shouldShowInAppMessagesAutomatically"] as? Bool ?? true,
        verificationMode: args["entitlementVerificationMode"] as? String,
        diagnosticsEnabled: args["diagnosticsEnabled"] as? Bool ?? false,
        automaticDeviceIdentifierCollectionEnabled:
          args["automaticDeviceIdentifierCollectionEnabled"] as? Bool ?? true,
        preferredLocale: args["preferredUILocaleOverride"] as? String,
        useExternalPurchaseCustomLinks: args["useExternalPurchaseCustomLinks"] as? Bool ?? false,
        enableExternalPurchasesInSimulator:
          args["enableExternalPurchasesInSimulator"] as? Bool ?? true,
        iamEnabled: false,
        keychainAccessGroup: nil)
      // The plugin forwards customer info updates and promoted purchases to Dart.
      purchases.delegate = plugin as? PurchasesDelegate
      result(nil)
    }
  }
}
