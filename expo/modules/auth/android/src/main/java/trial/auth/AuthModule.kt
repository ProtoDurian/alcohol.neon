package trial.auth

import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import expo.modules.kotlin.functions.Coroutine
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class AuthModule : Module() {
    override fun definition() = ModuleDefinition {
        Name("PichuAuth")
        Property("timezone") { java.util.TimeZone.getDefault().id }
        Property("packageName") { checkNotNull(appContext.reactContext).packageName }
        Function("hasMailApp") {
            val mail = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_EMAIL)
            appContext.reactContext?.packageManager?.queryIntentActivities(mail, 0)?.isNotEmpty() == true
        }
        Function("openMailApp") {
            val context = appContext.reactContext
            if (context == null) false else try {
                val mail = Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL)
                context.startActivity(mail.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                true
            } catch (_: ActivityNotFoundException) {
                false
            } catch (_: SecurityException) {
                false
            }
        }
        Function("readPrivate") { key: String ->
            try {
                privateFile(key).readFully().decodeToString()
            } catch (_: FileNotFoundException) {
                null
            }
        }
        AsyncFunction("writePrivate") Coroutine { key: String, value: String? ->
            withContext(Dispatchers.IO) {
                val file = privateFile(key)
                if (value == null) {
                    file.delete()
                } else {
                    val stream = file.startWrite()
                    try {
                        stream.write(value.encodeToByteArray())
                        file.finishWrite(stream)
                    } catch (error: Exception) {
                        file.failWrite(stream)
                        throw error
                    }
                }
            }
        }
        AsyncFunction("google") Coroutine { client: String ->
            val activity = checkNotNull(appContext.currentActivity)
            val option = GetSignInWithGoogleOption.Builder(client).build()
            val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
            try {
                val credential = CredentialManager.create(activity).getCredential(activity, request).credential
                check(credential is CustomCredential && credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL)
                GoogleIdTokenCredential.createFrom(credential.data).idToken
            } catch (_: GetCredentialCancellationException) {
                null
            } catch (_: Exception) {
                throw IllegalStateException("Google sign-in failed")
            }
        }
        AsyncFunction("request") Coroutine { url: String, method: String, headers: Map<String, String>, body: String? ->
            withContext(Dispatchers.IO) {
                try {
                    request(url, method, headers, body)
                } catch (_: Exception) {
                    throw IllegalStateException("Request failed")
                }
            }
        }
    }

    private fun privateFile(key: String): AtomicFile {
        require(key.matches(Regex("[a-z_]+")))
        return AtomicFile(File(checkNotNull(appContext.reactContext).filesDir, "$key.json"))
    }

    // Keep redirects and cookies inside this one interaction. A browser or
    // React Native's shared cookie store would outlive the sign-in attempt.
    private fun request(url: String, method: String, headers: Map<String, String>, body: String?): Map<String, Any> {
        val connection = URL(url).openConnection() as HttpsURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.connectTimeout = 30000
            connection.readTimeout = 30000
            connection.requestMethod = method
            headers.forEach { (name, value) -> connection.setRequestProperty(name, value) }
            if (body != null) {
                connection.doOutput = true
                connection.outputStream.use { it.write(body.toByteArray()) }
            }
            val status = connection.responseCode
            val stream = if (status >= 400) connection.errorStream else connection.inputStream
            return mapOf(
                "status" to status,
                "location" to connection.getHeaderField("Location").orEmpty(),
                "cookies" to connection.headerFields.entries.filter { it.key.equals("Set-Cookie", true) }.flatMap { it.value },
                "body" to stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            )
        } finally {
            connection.disconnect()
        }
    }
}
