package trial.device

import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition

class DeviceModule : Module() {
    override fun definition() = ModuleDefinition {
        Name("NeonDevice")

        Function("timezones") { java.time.ZoneId.getAvailableZoneIds().sorted() }

        // Started from the build's values, so the app carries no google-services.json.
        Function("startFirebase") { options: Map<String, String> ->
            val context = requireNotNull(appContext.reactContext).applicationContext
            if (FirebaseApp.getApps(context).isEmpty()) {
                FirebaseApp.initializeApp(
                    context,
                    FirebaseOptions.Builder()
                        .setApiKey(options.getValue("apiKey"))
                        .setApplicationId(options.getValue("appId"))
                        .setGcmSenderId(options.getValue("senderId"))
                        .setProjectId(options.getValue("projectId"))
                        .setStorageBucket(options.getValue("storageBucket"))
                        .build(),
                )
            }
        }
    }
}
