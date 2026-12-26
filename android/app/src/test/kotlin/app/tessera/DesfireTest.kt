package app.tessera

import org.junit.Assert.*
import org.junit.Test

/** Answers the way the data sheet of the chip says. */
private class OldCard(val settings: Int, val free: Int, var stopAfter: Int = Int.MAX_VALUE) {
    val areas = linkedMapOf("20814f" to HashMap<Int, ByteArray>())
    var names = HashMap<String, String>()
    private var here = "000000"
    private var sent = 0

    fun answer(a: ByteArray): ByteArray {
        if (++sent > stopAfter) throw java.io.IOException("gone")
        assertEquals(0x90, a[0].toInt() and 0xff)
        val d = if (a.size > 5) a.copyOfRange(5, a.size - 1) else ByteArray(0)
        if (a.size > 5) assertEquals(d.size, a[4].toInt() and 0xff)
        fun n(at: Int) = (d[at].toInt() and 0xff) or (d[at + 1].toInt() and 0xff shl 8) or (d[at + 2].toInt() and 0xff shl 16)
        fun say(code: Int, r: ByteArray = ByteArray(0)) = r + byteArrayOf(0x91.toByte(), code.toByte())
        return when (a[1].toInt() and 0xff) {
            0x5a -> d.hex().let { if (it == "000000" || it in areas) { here = it; say(0) } else say(0xa0) }
            0x45 -> say(0, byteArrayOf(settings.toByte(), 1))
            0x6e -> say(0, byteArrayOf(free.toByte(), (free shr 8).toByte(), (free shr 16).toByte()))
            0xca -> {
                assertEquals("000000", here)
                if (settings and 4 == 0) return say(0xae)
                val id = d.copyOf(3).hex()
                assertEquals("0f21", d.copyOfRange(3, 5).hex())
                names[d.copyOfRange(7, 14).hex()] = id
                areas[id] = HashMap()
                say(0)
            }
            0xcd -> { assertEquals(9, d.size); if (d[0].toInt() in areas[here]!!) return say(0xde); areas[here]!![d[0].toInt()] = ByteArray(n(6)); say(0) }
            0x3d -> {
                val f = areas[here]!![d[0].toInt()]!!
                assertTrue(a.size <= 60)
                assertEquals(d.size - 7, n(4))
                if (n(1) + n(4) > f.size) return say(0xbe)
                d.copyInto(f, n(1), 7)
                say(0)
            }
            0xbd -> {
                val f = areas[here]!![d[0].toInt()] ?: return say(0xf0)
                if (n(1) + n(4) > f.size) return say(0xbe)
                pending = f.copyOfRange(n(1), n(1) + n(4))
                next()
            }
            0xaf -> next()
            else -> say(0x1c)
        }
    }

    private var pending = ByteArray(0)
    private fun next(): ByteArray {
        val part = pending.copyOf(minOf(59, pending.size))
        pending = pending.copyOfRange(part.size, pending.size)
        return part + byteArrayOf(0x91.toByte(), if (pending.isEmpty()) 0 else 0xaf.toByte())
    }
}

class DesfireTest {
    private val message = ByteArray(300) { (it * 7).toByte() }
    private fun why(block: () -> Unit) = assertThrows(Desfire.Refused::class.java) { block() }.why

    @Test fun anOpenCardTakesAMessage() {
        val card = OldCard(0x0f, 2272)
        val chip = Desfire(card::answer)
        assertEquals(2272, chip.room())
        chip.write(message)
        // What a phone looks for: the name of the area, where the message is and how long it may be, and the message.
        val area = card.areas[card.names["d2760000850101"]]!!
        assertEquals("000f20003b00340406e10404000000", area[1]!!.hex())
        assertEquals(1024, area[2]!!.size)
        assertEquals(300, area[2]!!.word(0))
        assertArrayEquals(message, area[2]!!.copyOfRange(2, 302))
        // And again, into the same area.
        chip.write("d00000".bytes())
        assertEquals(2, card.areas.size)
        assertEquals("0003d00000", area[2]!!.copyOf(5).hex())
        assertTrue(card.areas["20814f"]!!.isEmpty())
    }

    @Test fun aClosedCardIsLeftAlone() {
        val card = OldCard(0x0b, 2272)
        val chip = Desfire(card::answer)
        assertNull(chip.room())
        assertEquals("closed", why { chip.write(message) })
        assertEquals(1, card.areas.size)
    }

    @Test fun tooLittleRoomChangesNothing() {
        val card = OldCard(0x0f, 400)
        assertEquals("small", why { Desfire(card::answer).write(message) })
        assertEquals(1, card.areas.size)
        assertEquals("small", why { Desfire(OldCard(0x0f, 4000)::answer).write(ByteArray(1100)) })
    }

    @Test fun takenAwayEarlyIsNeverHalfAMessage() {
        for (stop in 1..30) {
            val card = OldCard(0x0f, 2272, stop)
            try { Desfire(card::answer).write(message) } catch (_: java.io.IOException) {}
            card.stopAfter = Int.MAX_VALUE
            val text = card.areas[card.names["d2760000850101"]]?.get(2)
            if (text != null && text.word(0) != 0) assertArrayEquals(message, text.copyOfRange(2, 302))
            // Touched again, it is finished from wherever it was.
            Desfire(card::answer).write(message)
            assertEquals(2, card.areas.size)
            assertArrayEquals(message, card.areas[card.names["d2760000850101"]]!![2]!!.copyOfRange(2, 302))
        }
    }
}
