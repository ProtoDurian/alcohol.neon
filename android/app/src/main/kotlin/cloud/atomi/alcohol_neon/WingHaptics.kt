package cloud.atomi.alcohol_neon

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The perfect-week wing beats: a very light tap at a chosen strength. Uses
 * the lightest vibration primitive the phone has, low tick (Android 12+)
 * else tick (Android 11+), scaled. Phones without either get no tap; the
 * lift-off buzz still plays from Flutter.
 */
object WingHaptics {
    fun register(context: Context, messenger: BinaryMessenger) {
        val vibrator = vibrator(context)
        val primitive = lightest(vibrator)
        MethodChannel(messenger, "neon/haptics").setMethodCallHandler { call, result ->
            if (call.method != "tap") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val strength = (call.arguments as? Double ?: 0.0).toFloat().coerceIn(0f, 1f)
            if (primitive != null && vibrator != null && Build.VERSION.SDK_INT >= 30) {
                vibrator.vibrate(
                    VibrationEffect.startComposition()
                        .addPrimitive(primitive, strength)
                        .compose(),
                )
            }
            result.success(null)
        }
    }

    private fun vibrator(context: Context): Vibrator? =
        if (Build.VERSION.SDK_INT >= 31) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                ?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    private fun lightest(vibrator: Vibrator?): Int? {
        if (vibrator == null || !vibrator.hasVibrator() || Build.VERSION.SDK_INT < 30) return null
        if (Build.VERSION.SDK_INT >= 31 &&
            vibrator.areAllPrimitivesSupported(VibrationEffect.Composition.PRIMITIVE_LOW_TICK)
        ) {
            return VibrationEffect.Composition.PRIMITIVE_LOW_TICK
        }
        if (vibrator.areAllPrimitivesSupported(VibrationEffect.Composition.PRIMITIVE_TICK)) {
            return VibrationEffect.Composition.PRIMITIVE_TICK
        }
        return null
    }
}
