package cloud.atomi.alcohol_neon

import android.content.Intent
import android.nfc.NfcAdapter
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity, not FlutterActivity: airwallex_payment_flutter casts
// the host activity to androidx ComponentActivity, and FlutterActivity isn't one.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        RevenueCatTestStore.register(this, flutterEngine)
        NextUpNotification.register(this, flutterEngine.dartExecutor.binaryMessenger)
        WingHaptics.register(this, flutterEngine.dartExecutor.binaryMessenger)
        InviteHandoff.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // New habit: "Reminders are off" → Open settings, and the NFC
        // section (no reader, NFC off → Open NFC settings).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neon/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openNotificationSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                        )
                        result.success(null)
                    }
                    "nfcState" -> {
                        val adapter = NfcAdapter.getDefaultAdapter(this)
                        result.success(
                            when {
                                adapter == null -> "none"
                                !adapter.isEnabled -> "off"
                                else -> "on"
                            },
                        )
                    }
                    "openNfcSettings" -> {
                        startActivity(Intent(Settings.ACTION_NFC_SETTINGS))
                        result.success(null)
                    }
                    // Email sign-in: "Open email app" shows only when the
                    // phone has one, and opens it (or the phone's list).
                    "hasMailApp" -> {
                        val mail = Intent(Intent.ACTION_MAIN)
                            .addCategory(Intent.CATEGORY_APP_EMAIL)
                        result.success(
                            packageManager.queryIntentActivities(mail, 0).isNotEmpty(),
                        )
                    }
                    "openMailApp" -> {
                        try {
                            startActivity(
                                Intent.makeMainSelectorActivity(
                                    Intent.ACTION_MAIN,
                                    Intent.CATEGORY_APP_EMAIL,
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
