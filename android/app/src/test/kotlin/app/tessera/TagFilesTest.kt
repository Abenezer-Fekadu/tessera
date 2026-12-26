package app.tessera

import org.junit.Assert.*
import org.junit.Test

/** Reads the phone the way another phone does. */
class TagFilesTest {
    private var reads = 0
    private val tag = TagFiles { reads++ }
    private val message = ByteArray(700) { it.toByte() }
    private fun ask(hex: String, with: ByteArray? = message) = tag.answer(hex.bytes(), with).hex()

    @Test fun anotherPhoneReadsItAll() {
        assertEquals("9000", ask("00a4040007d276000085010100"))
        assertEquals("9000", ask("00a4000c02e103"))
        assertEquals("000f2000ff00ff0406e104fffe00ff9000", ask("00b000000f"))
        assertEquals("9000", ask("00a4000c02e104"))
        assertEquals("02bc9000", ask("00b0000002"))
        assertEquals(0, reads)
        var got = ByteArray(0)
        while (got.size < 700) {
            val at = got.size + 2
            val want = minOf(255, 700 - got.size)
            val part = tag.answer(byteArrayOf(0, 0xb0.toByte(), (at shr 8).toByte(), at.toByte(), want.toByte()), message)
            assertEquals("9000", part.copyOfRange(part.size - 2, part.size).hex())
            got += part.copyOf(part.size - 2)
        }
        assertArrayEquals(message, got)
        assertEquals(1, reads)
    }

    @Test fun saysNoToTheRest() {
        assertEquals("6a82", ask("00a4040007d276000085010100", null))
        assertEquals("6a82", ask("00a4000c02e104"))
        assertEquals("6a82", ask("00a4040007a000000003101000"))
        ask("00a4040007d276000085010100")
        assertEquals("6a82", ask("00b0000002"))
        assertEquals("6a82", ask("00a4000c02e105"))
        assertEquals("6b00", ask("00a4040020d2"))
        assertEquals("6d00", ask("00d6000002"))
        ask("00a4000c02e104")
        assertEquals("6b00", ask("00b07fff02"))
        tag.reset()
        assertEquals("6a82", ask("00b0000002"))
    }
}
