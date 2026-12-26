package app.tessera

import org.junit.Assert.*
import org.junit.Test

class BytesTest {
    @Test fun hexBothWays() = assertEquals("00ff7f80", "00ff7f80".bytes().hex())

    @Test fun findsATagInsideTemplates() {
        val file = "6f1a840e325041592e5359532e4444463031a5089f38029f1a500141".bytes()
        assertEquals("9f1a", tlv(file, 0x9f38)?.hex())
        assertEquals("41", tlv(file, 0x50)?.hex())
        assertNull(tlv(file, 0x5a))
    }

    @Test fun readsLongLengths() = assertEquals(200, tlv("708200cb5a81c8".bytes() + ByteArray(200), 0x5a)?.size)

    @Test fun survivesBrokenData() {
        val whole = "6f1a840e325041592e5359532e4444463031a5089f38029f1a500141".bytes()
        for (n in whole.indices) tlv(whole.copyOf(n), 0x50)
        for (n in 0..255) {
            val odd = ByteArray(3) { n.toByte() }
            tlv(odd, 0x50)
            lengths(odd)
        }
    }

    @Test fun addsUpWhatACardAsksFor() = assertEquals(4 + 6 + 2 + 1, lengths("9f66049f02069f1a029c01".bytes()))

    @Test fun findsTheNumberInBothPlaces() {
        assertEquals("4111111111111111", numberIn("70105a084111111111111111".bytes() + "5f340101".bytes() + ByteArray(2)))
        assertEquals("4111111111111111", numberIn("700e570c4111111111111111d2512201".bytes()))
        assertNull(numberIn("70035f2000".bytes()))
    }

    @Test fun fingerprintIsSteadyAndSaysNothing() {
        val salt = ByteArray(32) { it.toByte() }
        val one = fingerprint("4111111111111111", salt)
        assertEquals(one, fingerprint("4111111111111111", salt))
        assertNotEquals(one, fingerprint("4111111111111111", ByteArray(32)))
        assertNotEquals(one, fingerprint("4111111111111112", salt))
        assertEquals(24, one.length)
    }
}
