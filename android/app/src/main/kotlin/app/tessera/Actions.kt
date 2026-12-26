package app.tessera

import android.app.Activity
import android.app.NotificationManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.provider.AlarmClock
import android.provider.ContactsContract
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.view.KeyEvent
import androidx.core.graphics.drawable.toBitmap
import java.io.ByteArrayOutputStream

/** What a card can make the phone do. Each answers null when it is done, or a word that says why it is not. */
class Actions(private val activity: Activity) {
    private val audio = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val camera = activity.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    private val notices = activity.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private var lit = false
    private var voice: TextToSpeech? = null
    @Volatile private var canSpeak = false
    @Volatile private var toSay: String? = null
    private val torch = object : CameraManager.TorchCallback() {
        override fun onTorchModeChanged(id: String, enabled: Boolean) { if (id == lamp()) lit = enabled }
    }

    init {
        runCatching { camera.registerTorchCallback(torch, null) }
    }

    fun close() {
        voice?.shutdown()
        voice = null
        runCatching { camera.unregisterTorchCallback(torch) }
    }

    private fun lamp(): String? = runCatching {
        camera.cameraIdList.firstOrNull { camera.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true }
    }.getOrNull()

    fun run(type: String, with: Map<String, Any?>): String? = try {
        fun text(key: String) = with[key]?.toString().orEmpty()
        fun number(key: String) = (with[key] as? Number)?.toInt() ?: 0
        when (type) {
            "link" -> {
                val uri = Uri.parse(text("url"))
                // These would let a card reach into the phone instead of out to a page.
                if (uri.scheme?.lowercase() in setOf(null, "javascript", "file", "content", "intent", "android-app", "data")) "unsafe"
                else start(Intent(Intent.ACTION_VIEW, uri))
            }
            "app" -> activity.packageManager.getLaunchIntentForPackage(text("package")).let { if (it == null) "missing" else start(it) }
            "call" -> start(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", text("number"), null)))
            "message" -> start(Intent(Intent.ACTION_SENDTO, Uri.fromParts("smsto", text("number"), null)).putExtra("sms_body", text("text")))
            "map" -> start(Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q=" + Uri.encode(text("place")))))
            "timer" -> start(Intent(AlarmClock.ACTION_SET_TIMER).putExtra(AlarmClock.EXTRA_LENGTH, number("seconds"))
                .putExtra(AlarmClock.EXTRA_MESSAGE, text("label")).putExtra(AlarmClock.EXTRA_SKIP_UI, true))
            "alarm" -> start(Intent(AlarmClock.ACTION_SET_ALARM).putExtra(AlarmClock.EXTRA_HOUR, number("hour"))
                .putExtra(AlarmClock.EXTRA_MINUTES, number("minute")).putExtra(AlarmClock.EXTRA_MESSAGE, text("label"))
                .putExtra(AlarmClock.EXTRA_SKIP_UI, true))
            "torch" -> {
                val id = lamp()
                if (id == null) "missing" else {
                    camera.setTorchMode(id, when (text("to")) { "on" -> true; "off" -> false; else -> !lit })
                    null
                }
            }
            "ringer" -> {
                val mode = when (text("to")) { "silent" -> AudioManager.RINGER_MODE_SILENT; "vibrate" -> AudioManager.RINGER_MODE_VIBRATE; else -> AudioManager.RINGER_MODE_NORMAL }
                // Android guards the silent mode, and leaving it, with the same permission as Do Not Disturb.
                if ((mode == AudioManager.RINGER_MODE_SILENT || audio.ringerMode == AudioManager.RINGER_MODE_SILENT) && !quietAllowed()) askQuiet()
                else { audio.ringerMode = mode; null }
            }
            "quiet" -> if (!quietAllowed()) askQuiet() else {
                val on = when (text("to")) { "on" -> true; "off" -> false; else -> notices.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL }
                notices.setInterruptionFilter(if (on) NotificationManager.INTERRUPTION_FILTER_PRIORITY else NotificationManager.INTERRUPTION_FILTER_ALL)
                null
            }
            "volume" -> {
                val most = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                audio.setStreamVolume(AudioManager.STREAM_MUSIC, (most * number("percent") + 50) / 100, AudioManager.FLAG_SHOW_UI)
                null
            }
            "media" -> {
                val key = when (text("to")) { "next" -> KeyEvent.KEYCODE_MEDIA_NEXT; "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE; "play" -> KeyEvent.KEYCODE_MEDIA_PLAY; else -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE }
                audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, key))
                audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, key))
                null
            }
            "say" -> speak(text("text"))
            "wifi" -> wifi(text("name"), text("password"), text("security"))
            "settings" -> start(Intent(when (text("page")) {
                "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
                "display" -> Settings.ACTION_DISPLAY_SETTINGS
                "nfc" -> Settings.ACTION_NFC_SETTINGS
                "mobile" -> Settings.ACTION_NETWORK_OPERATOR_SETTINGS
                "airplane" -> Settings.ACTION_AIRPLANE_MODE_SETTINGS
                "sound" -> Settings.ACTION_SOUND_SETTINGS
                "battery" -> Intent.ACTION_POWER_USAGE_SUMMARY
                "location" -> Settings.ACTION_LOCATION_SOURCE_SETTINGS
                "wifi" -> if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_INTERNET_CONNECTIVITY else Settings.ACTION_WIFI_SETTINGS
                else -> Settings.ACTION_SETTINGS
            }))
            "copy" -> {
                val board = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                board.setPrimaryClip(ClipData.newPlainText("Tessera", text("text")))
                null
            }
            "contact" -> start(Intent(ContactsContract.Intents.Insert.ACTION).setType(ContactsContract.RawContacts.CONTENT_TYPE)
                .putExtra(ContactsContract.Intents.Insert.NAME, text("name")).putExtra(ContactsContract.Intents.Insert.PHONE, text("phone"))
                .putExtra(ContactsContract.Intents.Insert.EMAIL, text("email")).putExtra(ContactsContract.Intents.Insert.COMPANY, text("company")))
            else -> "unknown"
        }
    } catch (e: android.content.ActivityNotFoundException) {
        "missing"
    } catch (e: SecurityException) {
        "refused"
    } catch (e: Exception) {
        "failed"
    }

    private fun start(intent: Intent): String? {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return null
    }

    private fun speak(text: String): String? {
        val now = voice
        if (now != null && canSpeak) return if (now.speak(text, TextToSpeech.QUEUE_FLUSH, null, "tessera") == TextToSpeech.SUCCESS) null else "failed"
        if (activity.packageManager.queryIntentServices(Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE), 0).isEmpty()) return "missing"
        toSay = text
        // The voice takes a moment to wake up the first time, and then says what is waiting.
        if (now == null) voice = TextToSpeech(activity.applicationContext) { status ->
            activity.runOnUiThread {
                canSpeak = status == TextToSpeech.SUCCESS
                if (canSpeak) toSay?.let { voice?.speak(it, TextToSpeech.QUEUE_FLUSH, null, "tessera") } else voice = null
                toSay = null
            }
        }
        return null
    }

    private fun quietAllowed() = notices.isNotificationPolicyAccessGranted

    private fun askQuiet(): String {
        start(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
        return "permission"
    }

    private fun wifi(name: String, password: String, security: String): String? {
        if (Build.VERSION.SDK_INT < 30) {
            if (password.isNotEmpty()) run("copy", mapOf("text" to password))
            start(Intent(Settings.ACTION_WIFI_SETTINGS))
            return null
        }
        val network = WifiNetworkSuggestion.Builder().setSsid(name).apply {
            if (security != "open" && password.isNotEmpty()) if (security == "wpa3") setWpa3Passphrase(password) else setWpa2Passphrase(password)
        }.build()
        return start(Intent(Settings.ACTION_WIFI_ADD_NETWORKS).putParcelableArrayListExtra(Settings.EXTRA_WIFI_NETWORK_LIST, arrayListOf(network)))
    }

    fun apps(): List<Map<String, Any?>> {
        val pm = activity.packageManager
        val found = pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
        return found.distinctBy { it.activityInfo.packageName }.filter { it.activityInfo.packageName != activity.packageName }.map {
            mapOf("package" to it.activityInfo.packageName, "name" to it.loadLabel(pm).toString(), "icon" to runCatching {
                ByteArrayOutputStream().also { out -> it.loadIcon(pm).toBitmap(96, 96).compress(Bitmap.CompressFormat.PNG, 100, out) }.toByteArray()
            }.getOrNull())
        }.sortedBy { (it["name"] as String).lowercase() }
    }
}
