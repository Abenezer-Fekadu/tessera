package app.tessera

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Uri
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.SecureRandom
import java.util.concurrent.Executors

/** Between the phone and the Dart side: cards that arrive, the few things only Android can do, and files. */
class Bridge(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "tessera")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val actions = Actions(activity)
    private val prefs = activity.getSharedPreferences("tessera", Context.MODE_PRIVATE)
    private val adapter: NfcAdapter? = NfcAdapter.getDefaultAdapter(activity)

    private var ready = false
    private val waiting = ArrayList<Pair<String, Any?>>()
    private var front = false
    private var listening = true
    private var sound = false
    private var openedByCard = false
    private var quietUntil = 0L
    @Volatile private var deep = false
    @Volatile private var order: Map<String, Any?>? = null
    private var file: MethodChannel.Result? = null
    private var content: String? = null

    private val switched = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            tell("state", state())
            listen()
        }
    }

    init {
        channel.setMethodCallHandler(this)
        ContextCompat.registerReceiver(
            activity, switched, IntentFilter(NfcAdapter.ACTION_ADAPTER_STATE_CHANGED), ContextCompat.RECEIVER_EXPORTED,
        )
    }

    fun close() {
        channel.setMethodCallHandler(null)
        runCatching { activity.unregisterReceiver(switched) }
        actions.close()
        worker.shutdown()
        PhoneTag.share(activity, null)
    }

    // Cards.

    /** A card that was touched while the app was closed or behind another one. */
    fun arrived(intent: Intent?) {
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        if (intent.action != NfcAdapter.ACTION_TECH_DISCOVERED && intent.action != NfcAdapter.ACTION_TAG_DISCOVERED) return
        val tag = IntentCompat.getParcelableExtra(intent, NfcAdapter.EXTRA_TAG, Tag::class.java) ?: return
        openedByCard = true
        worker.execute {
            touched(tag, outside = true)
            main.post {
                // The reader finds the same card again when it starts. Once is enough.
                quietUntil = SystemClock.elapsedRealtime() + 1500
                openedByCard = false
                listen()
            }
        }
    }

    fun resumed() {
        front = true
        tell("state", state())
        listen()
    }

    fun paused() {
        front = false
        runCatching { adapter?.disableReaderMode(activity) }
    }

    private fun listen() {
        val nfc = adapter ?: return
        if (!front || openedByCard) return
        try {
            if (!listening) return nfc.disableReaderMode(activity)
            var flags = NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or NfcAdapter.FLAG_READER_NFC_F or NfcAdapter.FLAG_READER_NFC_V
            if (!sound) flags = flags or NfcAdapter.FLAG_READER_NO_PLATFORM_SOUNDS
            nfc.enableReaderMode(activity, { tag ->
                if (SystemClock.elapsedRealtime() >= quietUntil) runCatching { worker.execute { touched(tag, outside = false) } }
            }, flags, Bundle().apply { putInt(NfcAdapter.EXTRA_READER_PRESENCE_CHECK_DELAY, 400) })
        } catch (_: Exception) {
            // NFC was switched off in between. The state says so.
        }
    }

    private fun touched(tag: Tag, outside: Boolean) {
        val todo = order
        if (todo != null && !outside) {
            tell("touch", null)
            val done = if (todo["op"] == "lock") TagWriter.lock(tag)
            else TagWriter.write(tag, todo["bytes"] as ByteArray, todo["lock"] == true, todo["only"] as? String, todo["area"] == true)
            if (done["ok"] == true && todo["again"] != true) order = null
            tell("written", done + ("id" to tag.id.hex()))
        } else {
            tell("touch", null)
            tell("card", CardReader(tag, deep, salt()).read() + ("outside" to outside))
        }
    }

    fun installed(how: String) = tell("installed", how)

    fun shared() = tell("shared", null)

    private fun salt(): ByteArray {
        prefs.getString("salt", null)?.let { return it.bytes() }
        val new = ByteArray(32).also { SecureRandom().nextBytes(it) }
        prefs.edit().putString("salt", new.hex()).commit()
        return new
    }

    private fun state(): String = when {
        adapter == null -> "none"
        adapter.isEnabled -> "on"
        else -> "off"
    }

    private fun tell(what: String, value: Any?) {
        main.post { if (ready) channel.invokeMethod(what, value) else waiting += what to value }
    }

    // Calls from Dart.

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ready" -> {
                ready = true
                val me = activity.packageManager.getPackageInfo(activity.packageName, 0)
                result.success(mapOf(
                    "dir" to activity.filesDir.path,
                    "state" to state(),
                    "share" to activity.packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION),
                    "version" to me.versionName,
                    "cache" to activity.cacheDir.path,
                    "build" to PackageInfoCompat.getLongVersionCode(me).toInt(),
                    "installed" to me.firstInstallTime,
                    "updated" to me.lastUpdateTime,
                    "sdk" to Build.VERSION.SDK_INT,
                ))
                waiting.forEach { channel.invokeMethod(it.first, it.second) }
                waiting.clear()
            }
            "options" -> {
                deep = call.argument<Boolean>("deep") == true
                sound = call.argument<Boolean>("sound") == true
                background(call.argument<Boolean>("background") != false)
                listen()
                result.success(null)
            }
            "order" -> { order = call.arguments(); result.success(null) }
            "share" -> {
                val bytes = call.arguments<ByteArray?>()
                PhoneTag.share(activity, bytes)
                listening = bytes == null
                listen()
                result.success(null)
            }
            "nfcSettings" -> { open(Settings.ACTION_NFC_SETTINGS) || open(Settings.ACTION_WIRELESS_SETTINGS); result.success(null) }
            "leave" -> result.success(activity.moveTaskToBack(true))
            "act" -> result.success(actions.run(call.argument("type")!!, call.argument("with") ?: emptyMap()))
            "wifi" -> result.success(activity.getSystemService(ConnectivityManager::class.java)?.let { it.activeNetwork != null && !it.isActiveNetworkMetered } == true)
            // Installing ends the app. Not while someone is choosing a file for it.
            "install" -> if (file != null && call.argument<Boolean>("quietly") == true) result.success("busy") else Thread {
                val wrong = runCatching {
                    Installer.install(activity, call.argument("path")!!, call.argument("sha") ?: "", call.argument<Boolean>("quietly") == true)
                }.getOrElse { it.message ?: "Android did not install it" }
                main.post { result.success(wrong) }
            }.start()
            "apps" -> Thread { val apps = actions.apps(); main.post { result.success(apps) } }.start()
            "send" -> {
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments<String>())
                activity.startActivity(Intent.createChooser(send, null))
                result.success(null)
            }
            "save" -> ask(result, call.argument("text"), Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE).setType(call.argument("mime")!!)
                .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")), SAVE)
            "load" -> ask(result, null, Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), LOAD)
            else -> result.notImplemented()
        }
    }

    private fun open(action: String) = runCatching { activity.startActivity(Intent(action)) }.isSuccess

    /** Whether a card opens the app from outside it. Android remembers this, also while the app is closed. */
    private fun background(on: Boolean) {
        activity.packageManager.setComponentEnabledSetting(
            ComponentName(activity.packageName, "app.tessera.Touch"),
            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
    }

    // Files.

    private fun ask(result: MethodChannel.Result, text: String?, intent: Intent, code: Int) {
        file?.success(null)
        file = result
        content = text
        @Suppress("DEPRECATION")
        runCatching { activity.startActivityForResult(intent, code) }.onFailure { file = null; result.success(null) }
    }

    fun answered(code: Int, outcome: Int, data: Intent?): Boolean {
        if (code != SAVE && code != LOAD) return false
        val result = file ?: return true
        file = null
        val uri: Uri? = data?.data
        if (outcome != Activity.RESULT_OK || uri == null) { result.success(null); return true }
        val text = content
        content = null
        Thread {
            val answer: Any? = runCatching {
                if (code == SAVE) {
                    activity.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(text!!.toByteArray()) }
                    "saved"
                } else activity.contentResolver.openInputStream(uri)!!.use { input ->
                    val bytes = input.readNBytesUpTo(20_000_000)
                    String(bytes, Charsets.UTF_8)
                }
            }.getOrElse { "failed" }
            main.post { result.success(answer) }
        }.start()
        return true
    }

    private fun java.io.InputStream.readNBytesUpTo(most: Int): ByteArray {
        val all = java.io.ByteArrayOutputStream()
        val part = ByteArray(16384)
        while (all.size() < most) {
            val n = read(part)
            if (n < 0) break
            all.write(part, 0, n)
        }
        return all.toByteArray()
    }

    companion object {
        @Volatile var ui: Bridge? = null
        private const val SAVE = 7101
        private const val LOAD = 7102
    }
}
