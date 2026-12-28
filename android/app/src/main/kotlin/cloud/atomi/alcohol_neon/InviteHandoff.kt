package cloud.atomi.alcohol_neon

import android.content.Context
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * An invite tapped before install: argon's Play link carries the invite link in
 * its install referrer (Play Install Referrer API). "find" answers
 * {link, clickedAt (seconds)} or null. The app asks once, on the first launch
 * (InviteHandoff in Dart).
 */
object InviteHandoff {
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "neon/invite_handoff").setMethodCallHandler { call, result ->
            if (call.method != "find") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val client = InstallReferrerClient.newBuilder(context.applicationContext).build()
            var answered = false
            fun answer(value: Map<String, Any>?) {
                if (answered) return
                answered = true
                result.success(value)
                runCatching { client.endConnection() }
            }
            runCatching {
                client.startConnection(object : InstallReferrerStateListener {
                    override fun onInstallReferrerSetupFinished(code: Int) {
                        if (code != InstallReferrerClient.InstallReferrerResponse.OK) {
                            answer(null)
                            return
                        }
                        val details = runCatching { client.installReferrer }.getOrNull()
                        val link = details?.installReferrer
                        answer(
                            if (link.isNullOrEmpty()) null
                            else mapOf("link" to link, "clickedAt" to details.referrerClickTimestampSeconds),
                        )
                    }

                    override fun onInstallReferrerServiceDisconnected() = answer(null)
                })
            }.onFailure { answer(null) }
        }
    }
}
