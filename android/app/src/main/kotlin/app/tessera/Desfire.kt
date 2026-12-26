package app.tessera

/**
 * What can be done with a DESFire card without knowing a key. Whoever issued it decides whether strangers may still
 * add an area of their own to the free memory. Where that was left open, an old card can hold a message like a tag
 * does. The areas of the issuer are not touched.
 */
class Desfire(private val send: (ByteArray) -> ByteArray) {
    class Refused(val why: String) : Exception(why)

    /** The last answer of the card: 0 is good. */
    var status = -1
        private set

    /** A command in its ISO wrapping, with the frames that follow. Null when the card says no. */
    fun ask(command: Int, data: ByteArray = ByteArray(0)): ByteArray? {
        var all = ByteArray(0)
        var apdu = byteArrayOf(0x90.toByte(), command.toByte(), 0, 0) + (if (data.isEmpty()) data else byteArrayOf(data.size.toByte()) + data) + 0
        for (frame in 0..200) {
            val r = send(apdu)
            status = -1
            if (r.size < 2 || r[r.size - 2] != 0x91.toByte()) return null
            all += r.copyOf(r.size - 2)
            status = r.last().toInt() and 0xff
            when (status) {
                0x00 -> return all
                0xaf -> apdu = byteArrayOf(0x90.toByte(), 0xaf.toByte(), 0, 0, 0)
                else -> return null
            }
        }
        return null
    }

    /** Free bytes, when anyone may add an area. Null when only the issuer may, or when the card does not say. */
    fun room(): Int? {
        ask(SELECT, ByteArray(3)) ?: return null
        val settings = ask(0x45) ?: return null
        if (settings.isEmpty() || settings[0].toInt() and 0x04 == 0) return null
        val free = ask(0x6e) ?: return null
        return if (free.size == 3) number(free) else null
    }

    /** Makes the area if it is not there yet, puts the message in it and reads it back. */
    fun write(message: ByteArray) {
        ask(SELECT, ByteArray(3)) ?: throw Refused("unsupported")
        val there = ask(SELECT, AREA) != null
        if ((if (there) most() else 0) == 0) {
            // New, or taken away half way through the last time. Then what is there already is kept.
            val free = room() ?: throw Refused("closed")
            val size = minOf(1024, (free - 192) / 32 * 32)
            if (size < message.size + 2) throw Refused("small")
            if (!there) make(0xca, AREA + "0f2110e1d2760000850101".bytes())
            make(SELECT, AREA)
            make(0xcd, "0103e100eeee0f0000".bytes())
            make(0xcd, "0204e100eeee".bytes() + three(size))
            put(2, 0, byteArrayOf(0, 0))
            put(1, 0, "000f20003b00340406e104".bytes() + byteArrayOf((size shr 8).toByte(), size.toByte(), 0, 0))
        }
        if (most() < message.size + 2) throw Refused("small")
        // The length goes last, so that a card that is taken away early is empty and not half full.
        put(2, 0, byteArrayOf(0, 0))
        for (at in message.indices step PART) put(2, at + 2, message.copyOfRange(at, minOf(message.size, at + PART)))
        put(2, 0, byteArrayOf((message.size shr 8).toByte(), message.size.toByte()))
        val back = ask(READ, byteArrayOf(2) + three(0) + three(message.size + 2))
        if (back == null || back.size != message.size + 2 || !back.copyOfRange(2, back.size).contentEquals(message)) throw Refused("verify")
    }

    /** How long a message may be, with its length in front. 0 while the area is not finished. */
    private fun most(): Int = ask(READ, byteArrayOf(1) + three(0) + three(15))?.takeIf { it.size == 15 }?.word(11) ?: 0

    private fun make(command: Int, data: ByteArray) {
        ask(command, data)
        when (status) {
            0x00, 0xde -> {} // Done, or it was there.
            0x0e -> throw Refused("small")
            else -> throw Refused("closed")
        }
    }

    private fun put(file: Int, at: Int, data: ByteArray) {
        ask(0x3d, byteArrayOf(file.toByte()) + three(at) + three(data.size) + data) ?: throw Refused("verify")
    }

    private fun number(b: ByteArray) = (b[0].toInt() and 0xff) or (b[1].toInt() and 0xff shl 8) or (b[2].toInt() and 0xff shl 16)
    private fun three(n: Int) = byteArrayOf(n.toByte(), (n shr 8).toByte(), (n shr 16).toByte())

    companion object {
        private const val SELECT = 0x5a
        private const val READ = 0xbd
        private const val PART = 40

        /** The number that NXP gives to the area with a message. */
        private val AREA = "10eeee".bytes()
    }
}
