package cloud.atomi.alcohol_neon

import android.app.Activity
import com.revenuecat.purchases.DangerousSettings
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.Store
import com.revenuecat.purchases.common.PlatformInfo
import com.revenuecat.purchases.hybridcommon.configure
import com.revenuecat.purchases.hybridcommon.mappers.mapAsync
import com.revenuecat.purchases.interfaces.UpdatedCustomerInfoListener
import com.revenuecat.purchases_flutter.PurchasesFlutterPlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Pichu uses RevenueCat's Test Store key (test_…), also in its Play testing
 * builds. RevenueCat ends a build that isn't debuggable when it uses one,
 * unless the configuration sets forceAllowTestStoreInReleaseBuilds, which
 * purchases_flutter can't pass. So on pichu, a setup with a test_ key runs
 * here, as purchases_flutter 11.0.7 does it but with that setting; every
 * other call goes to the plugin. Pichu's package never goes to Google Play's
 * production track; pikachu and raichu keep the check.
 *
 * When https://github.com/RevenueCat/purchases-flutter/pull/1923 ships, delete
 * this and set PurchasesConfiguration.forceAllowTestStoreInReleaseBuilds for
 * pichu in Dart instead.
 */
object RevenueCatTestStore {
    private const val PICHU = "cloud.durian.pichu.alcohol.neon.app"
    private const val CHANNEL = "purchases_flutter"

    fun register(activity: Activity, engine: FlutterEngine) {
        if (activity.packageName != PICHU) return
        val plugin = engine.plugins.get(PurchasesFlutterPlugin::class.java)
            as? MethodChannel.MethodCallHandler ?: return
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            val apiKey = call.argument<String>("apiKey")
            if (call.method != "setupPurchases" || apiKey?.startsWith("test_") != true) {
                plugin.onMethodCall(call, result)
                return@setMethodCallHandler
            }
            configure(
                context = activity.applicationContext,
                apiKey = apiKey,
                appUserID = call.argument("appUserId"),
                purchasesAreCompletedBy = call.argument("purchasesAreCompletedBy"),
                platformInfo = PlatformInfo("flutter", "11.0.7"),
                store = Store.PLAY_STORE,
                dangerousSettings = DangerousSettings().apply {
                    forceAllowTestStoreInReleaseBuilds()
                },
                shouldShowInAppMessagesAutomatically =
                    call.argument("shouldShowInAppMessagesAutomatically"),
                verificationMode = call.argument("entitlementVerificationMode"),
                pendingTransactionsForPrepaidPlansEnabled =
                    call.argument("pendingTransactionsForPrepaidPlansEnabled"),
                diagnosticsEnabled = call.argument("diagnosticsEnabled"),
                automaticDeviceIdentifierCollectionEnabled =
                    call.argument("automaticDeviceIdentifierCollectionEnabled"),
                preferredLocale = call.argument("preferredUILocaleOverride"),
            )
            Purchases.sharedInstance.updatedCustomerInfoListener =
                UpdatedCustomerInfoListener { info ->
                    info.mapAsync { map ->
                        activity.runOnUiThread {
                            channel.invokeMethod("Purchases-CustomerInfoUpdated", map)
                        }
                    }
                }
            result.success(null)
        }
    }
}
