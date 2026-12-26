package app.tessera

import android.nfc.FormatException
import android.nfc.NdefMessage
import android.nfc.Tag
import android.nfc.TagLostException
import android.nfc.tech.IsoDep
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable
import java.io.IOException

/** Writes, checks what was written by reading it back, and only then locks. */
object TagWriter {
    class Refused(val why: String) : Exception(why)

    /**
     * [only] is the serial number of the one card that is meant, and [area] allows to add an area to an old card.
     */
    fun write(tag: Tag, bytes: ByteArray, lock: Boolean, only: String?, area: Boolean): Map<String, Any?> = answer {
        if (only != null && tag.id.hex() != only) throw Refused("other")
        val message = NdefMessage(bytes)
        val ndef = Ndef.get(tag)
        if (ndef != null) {
            use(ndef) {
                if (!ndef.isWritable) throw Refused("readonly")
                if (ndef.maxSize < bytes.size) throw Refused("small")
                if (lock && !ndef.canMakeReadOnly()) throw Refused("nolock")
                ndef.writeNdefMessage(message)
                if (ndef.ndefMessage != message) throw Refused("verify")
                if (lock && !ndef.makeReadOnly()) throw Refused("nolock")
            }
        } else if (area && IsoDep.get(tag) != null) {
            if (lock) throw Refused("nolock")
            val card = IsoDep.get(tag)
            use(card) {
                card.timeout = 2000
                Desfire(card::transceive).write(bytes)
            }
        } else {
            val blank = NdefFormatable.get(tag) ?: throw Refused("unsupported")
            use(blank) { if (lock) blank.formatReadOnly(message) else blank.format(message) }
        }
        mapOf("bytes" to bytes.size, "locked" to lock)
    }

    fun lock(tag: Tag): Map<String, Any?> = answer {
        val ndef = Ndef.get(tag) ?: throw Refused("unsupported")
        use(ndef) {
            if (!ndef.isWritable) throw Refused("readonly")
            if (!ndef.canMakeReadOnly() || !ndef.makeReadOnly()) throw Refused("nolock")
        }
        mapOf("locked" to true)
    }

    private inline fun use(tech: android.nfc.tech.TagTechnology, block: () -> Unit) {
        try {
            tech.connect()
            block()
        } finally {
            try { tech.close() } catch (_: Exception) {}
        }
    }

    private inline fun answer(block: () -> Map<String, Any?>): Map<String, Any?> = try {
        block() + ("ok" to true)
    } catch (e: Refused) {
        mapOf("ok" to false, "why" to e.why)
    } catch (e: Desfire.Refused) {
        mapOf("ok" to false, "why" to e.why)
    } catch (e: TagLostException) {
        mapOf("ok" to false, "why" to "lost")
    } catch (e: SecurityException) {
        mapOf("ok" to false, "why" to "lost") // The card was exchanged for another one.
    } catch (e: FormatException) {
        mapOf("ok" to false, "why" to "unsupported")
    } catch (e: IOException) {
        mapOf("ok" to false, "why" to "lost")
    } catch (e: Exception) {
        mapOf("ok" to false, "why" to "unsupported")
    }
}
