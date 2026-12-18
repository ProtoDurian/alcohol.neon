package cloud.atomi.alcohol_neon

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity, not FlutterActivity: airwallex_payment_flutter casts
// the host activity to androidx ComponentActivity, and FlutterActivity isn't one.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NextUpNotification.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // New habit's "Reminders are off" → Open settings.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neon/settings")
            .setMethodCallHandler { call, result ->
                if (call.method != "openNotificationSettings") return@setMethodCallHandler result.notImplemented()
                startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                )
                result.success(null)
            }
    }
}
