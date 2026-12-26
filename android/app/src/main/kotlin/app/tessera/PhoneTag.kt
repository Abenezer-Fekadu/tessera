package app.tessera

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.nfc.cardemulation.HostApduService
import android.os.Bundle

/**
 * The phone as an NFC tag (Type 4): another phone that touches it reads a link, a contact or a network. It is only
 * switched on while the sharing screen is open.
 */
class PhoneTag : HostApduService() {
    private val tag = TagFiles { Bridge.ui?.shared() }

    override fun processCommandApdu(apdu: ByteArray, extras: Bundle?): ByteArray = tag.answer(apdu, message)

    override fun onDeactivated(reason: Int) = tag.reset()

    companion object {
        @Volatile private var message: ByteArray? = null

        fun share(context: Context, bytes: ByteArray?) {
            message = bytes
            context.packageManager.setComponentEnabledSetting(
                ComponentName(context, PhoneTag::class.java),
                if (bytes == null) PackageManager.COMPONENT_ENABLED_STATE_DISABLED else PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }
}

/** The two files of a Type 4 tag, and the three commands that reach them. */
class TagFiles(private val onRead: () -> Unit) {
    private var chosen: Int? = null
    private var inside = false

    fun reset() {
        chosen = null
        inside = false
    }

    fun answer(apdu: ByteArray, message: ByteArray?): ByteArray {
        if (message == null || apdu.size < 4) return NOT_FOUND
        val p1 = apdu[2].toInt() and 0xff
        val p2 = apdu[3].toInt() and 0xff
        when (apdu[1].toInt() and 0xff) {
            0xa4 -> {
                val size = if (apdu.size > 4) apdu[4].toInt() and 0xff else 0
                if (apdu.size < 5 + size) return WRONG
                val name = apdu.copyOfRange(5, 5 + size)
                if (p1 == 4) {
                    inside = name.contentEquals(APP)
                    chosen = null
                    return if (inside) OK else NOT_FOUND
                }
                val file = if (size == 2) name.word(0) else 0
                if (!inside || file != CAPABILITIES && file != CONTENT) return NOT_FOUND
                chosen = file
                return OK
            }
            0xb0 -> {
                val file = when (chosen) {
                    CAPABILITIES -> "000f2000ff00ff0406e104fffe00ff".bytes()
                    CONTENT -> byteArrayOf((message.size shr 8).toByte(), message.size.toByte()) + message
                    else -> return NOT_FOUND
                }
                val from = p1 shl 8 or p2
                if (from > file.size) return WRONG
                val want = (if (apdu.size > 4) apdu[4].toInt() and 0xff else 0).let { if (it == 0) 256 else it }
                val to = minOf(file.size, from + want)
                if (chosen == CONTENT && to == file.size && from + want > 2) onRead()
                return file.copyOfRange(from, to) + OK
            }
        }
        return UNKNOWN
    }

    companion object {
        private val APP = "d2760000850101".bytes()
        private const val CAPABILITIES = 0xe103
        private const val CONTENT = 0xe104
        private val OK = "9000".bytes()
        private val NOT_FOUND = "6a82".bytes()
        private val WRONG = "6b00".bytes()
        private val UNKNOWN = "6d00".bytes()
    }
}
