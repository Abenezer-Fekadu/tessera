package app.tessera

import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

fun ByteArray.hex(): String = joinToString("") { "%02x".format(it) }

fun String.bytes(): ByteArray = ByteArray(length / 2) { substring(it * 2, it * 2 + 2).toInt(16).toByte() }

fun ByteArray.word(at: Int): Int = (this[at].toInt() and 0xff shl 8) or (this[at + 1].toInt() and 0xff)

/** The first value with this tag in BER-TLV data, looking inside the templates too. */
fun tlv(data: ByteArray, wanted: Int): ByteArray? {
    var i = 0
    while (i < data.size) {
        val first = data[i++].toInt() and 0xff
        if (first == 0 || first == 0xff) continue
        var tag = first
        if (first and 0x1f == 0x1f) do {
            if (i >= data.size) return null
            tag = tag shl 8 or (data[i].toInt() and 0xff)
        } while (data[i++].toInt() and 0x80 != 0)
        if (i >= data.size) return null
        var length = data[i++].toInt() and 0xff
        if (length and 0x80 != 0) {
            val n = length and 0x7f
            if (n > 2 || i + n > data.size) return null
            length = 0
            repeat(n) { length = length shl 8 or (data[i++].toInt() and 0xff) }
        }
        if (i + length > data.size) return null
        val value = data.copyOfRange(i, i + length)
        if (tag == wanted) return value
        if (first and 0x20 != 0) tlv(value, wanted)?.let { return it }
        i += length
    }
    return null
}

/** How many bytes a list of tags and lengths (a PDOL) asks for. */
fun lengths(list: ByteArray): Int {
    var i = 0
    var sum = 0
    while (i < list.size) {
        if (list[i++].toInt() and 0x1f == 0x1f) while (i < list.size && list[i++].toInt() and 0x80 != 0) { /* a longer tag */ }
        if (i < list.size) sum += list[i++].toInt() and 0xff
    }
    return sum
}

/** The card number in a record, from the number itself or from the track that holds it. */
fun numberIn(record: ByteArray): String? {
    val digits = (tlv(record, 0x5a) ?: tlv(record, 0x57))?.hex()?.takeWhile { it.isDigit() }
    return digits?.takeIf { it.length in 12..19 }
}

fun fingerprint(secret: String, salt: ByteArray): String {
    val mac = Mac.getInstance("HmacSHA256")
    mac.init(SecretKeySpec(salt, "HmacSHA256"))
    return mac.doFinal(secret.toByteArray()).copyOf(12).hex()
}
