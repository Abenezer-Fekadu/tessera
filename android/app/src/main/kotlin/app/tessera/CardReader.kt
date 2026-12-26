package app.tessera

import android.nfc.Tag
import android.nfc.tech.IsoDep
import android.nfc.tech.MifareClassic
import android.nfc.tech.MifareUltralight
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable
import android.nfc.tech.NfcA
import android.nfc.tech.NfcB
import android.nfc.tech.NfcF
import android.nfc.tech.NfcV
import android.nfc.tech.TagTechnology

/**
 * Takes down what a card says, without judging it. Everything here is a read that the card answers to anyone; the
 * meaning is worked out in Dart, where it can be tested without a card.
 */
class CardReader(private val tag: Tag, private val deep: Boolean, private val salt: ByteArray) {
    private val out = HashMap<String, Any?>()

    fun read(): Map<String, Any?> {
        val started = System.nanoTime()
        out["id"] = tag.id.hex()
        out["techs"] = tag.techList.map { it.substringAfterLast('.') }
        part { basics() }
        part { ndef() }
        // One card can offer more than one of these. A failure in one says nothing about the next.
        if (IsoDep.get(tag) != null) part { iso() }
        if (NfcF.get(tag) != null) part { felica() }
        if (NfcV.get(tag) != null) part { vicinity() }
        if (IsoDep.get(tag) == null && MifareClassic.get(tag) == null && NfcA.get(tag) != null) part { type2() }
        if (MifareClassic.get(tag) != null) part { classic() }
        out["ms"] = ((System.nanoTime() - started) / 1_000_000).toInt()
        return out
    }

    /** Lost cards and refusals end one part, never the reading. */
    private inline fun part(block: () -> Unit) {
        try {
            block()
        } catch (e: Exception) {
            out["cut"] = true
        }
    }

    private inline fun <T : TagTechnology> T.open(block: (T) -> Unit) {
        try {
            connect()
            block(this)
        } finally {
            try { close() } catch (_: Exception) {}
        }
    }

    private fun basics() {
        NfcA.get(tag)?.let { out["sak"] = it.sak.toInt() and 0xff; out["atqa"] = it.atqa.hex() }
        NfcB.get(tag)?.let { out["bApp"] = it.applicationData?.hex(); out["bProto"] = it.protocolInfo?.hex() }
        NfcF.get(tag)?.let { out["pmm"] = it.manufacturer?.hex(); out["system"] = it.systemCode?.hex() }
        NfcV.get(tag)?.let { out["dsfid"] = it.dsfId.toInt() and 0xff }
        IsoDep.get(tag)?.let { out["hist"] = it.historicalBytes?.hex(); out["hiLayer"] = it.hiLayerResponse?.hex() }
        MifareUltralight.get(tag)?.let { out["ultralight"] = it.type }
    }

    private fun ndef() {
        val ndef = Ndef.get(tag)
        if (ndef != null) {
            out["ndef"] = mapOf(
                "raw" to ndef.cachedNdefMessage?.toByteArray(),
                "max" to ndef.maxSize,
                "writable" to ndef.isWritable,
                "canLock" to runCatching { ndef.canMakeReadOnly() }.getOrDefault(false),
                "type" to ndef.type,
            )
        }
        out["formatable"] = NdefFormatable.get(tag) != null
    }

    // ISO 14443-4: transit purses, DESFire, bank cards.

    private fun iso() = IsoDep.get(tag).open { card ->
        card.timeout = 1200
        val hist = card.historicalBytes
        if (hist != null && hist.size == 1 && hist[0] == 0x80.toByte() && desfire(card)) return@open
        val apps = ArrayList<Map<String, Any?>>()
        for (aid in KOREAN) {
            val fci = card.apdu("00a40400" + size(aid) + aid + "00") ?: continue
            apps += mapOf(
                "aid" to aid, "fci" to fci.hex(),
                "balance" to card.apdu("904c000004")?.hex(),
                "log" to records(card, 4, 20),
            )
            break
        }
        if (apps.isEmpty()) {
            val fci = card.apdu("00a4040008${UNION}00")
            if (fci != null) apps += mapOf(
                "aid" to UNION, "fci" to fci.hex(),
                "balance" to card.apdu("805c000204")?.hex(),
                "overdraft" to card.apdu("805c010204")?.hex(),
                "info" to card.apdu("00b0950000")?.hex(),
                "log" to records(card, 0x18, 10),
            )
        }
        if (apps.isEmpty() && card.apdu("00a40000024000") != null) {
            val purse = card.apdu("9032030000")
            if (purse != null && purse.size >= 62) apps += mapOf(
                "aid" to "cepas", "purse" to purse.hex(), "history" to card.apdu("903203000100" + "00")?.hex(),
            )
        }
        if (apps.isEmpty()) bank(card)
        out["apps"] = apps
    }

    private fun records(card: IsoDep, sfi: Int, most: Int): List<String> {
        val all = ArrayList<String>()
        for (n in 1..most) {
            val r = card.apdu("00b2%02x%02x00".format(n, sfi shl 3 or 4)) ?: break
            all += r.hex()
        }
        return all
    }

    private fun desfire(card: IsoDep): Boolean {
        val version = native(card, 0x60) ?: return false
        val apps = native(card, 0x6a) ?: ByteArray(0)
        val ids = apps.toList().chunked(3).filter { it.size == 3 }.map { it.toByteArray().hex() }
        val files = HashMap<String, String>()
        for ((app, numbers) in OPEN_FILES) {
            if (app !in ids || native(card, 0x5a, app.bytes()) == null) continue
            for (n in numbers) native(card, 0xbd, byteArrayOf(n.toByte(), 0, 0, 0, 0, 0, 0))?.let { files["$app/$n"] = it.hex() }
        }
        out["desfire"] = mapOf("version" to version.hex(), "apps" to ids, "files" to files)
        return true
    }

    /** A DESFire command in its ISO wrapping, with the frames that follow. Null when the card says no. */
    private fun native(card: IsoDep, command: Int, data: ByteArray = ByteArray(0)): ByteArray? {
        var all = ByteArray(0)
        var apdu = byteArrayOf(0x90.toByte(), command.toByte(), 0, 0) + (if (data.isEmpty()) data else byteArrayOf(data.size.toByte()) + data) + 0
        for (frame in 0..200) {
            val r = card.transceive(apdu)
            if (r.size < 2 || r[r.size - 2] != 0x91.toByte()) return null
            all += r.copyOf(r.size - 2)
            when (r.last().toInt() and 0xff) {
                0x00 -> return all
                0xaf -> apdu = byteArrayOf(0x90.toByte(), 0xaf.toByte(), 0, 0, 0)
                else -> return null
            }
        }
        return null
    }

    /**
     * Many bank cards give a new serial number at every touch, so they cannot be known again by it. The card number is
     * read here for one purpose: to turn it into a fingerprint with a key that never leaves this phone. The number
     * itself is not returned, shown or stored.
     */
    private fun bank(card: IsoDep) {
        val directory = card.apdu("00a404000e325041592e5359532e444446303100") ?: return
        val aid = tlv(directory, 0x4f) ?: return
        val app = card.apdu("00a40400" + "%02x".format(aid.size) + aid.hex() + "00") ?: return
        var number = number(card)
        if (number == null) {
            // Some cards only open their records after they are asked what they can do. No amount, no payment.
            val wants = tlv(app, 0x9f38)?.let(::lengths) ?: 0
            if (wants <= 250) {
                val zeros = "00".repeat(wants)
                val answer = card.apdu("80a80000%02x83%02x%s00".format(wants + 2, wants, zeros))
                number = answer?.let(::numberIn) ?: number(card)
            }
        }
        out["bank"] = mapOf(
            "aid" to aid.hex(),
            "label" to tlv(app, 0x50)?.toString(Charsets.US_ASCII)?.filter { it.code in 32..126 }?.trim(),
            "print" to number?.let { fingerprint(it, salt) },
        )
    }

    private fun number(card: IsoDep): String? {
        for (sfi in 1..3) for (n in 1..4) {
            val r = card.apdu("00b2%02x%02x00".format(n, sfi shl 3 or 4)) ?: break
            numberIn(r)?.let { return it }
        }
        return null
    }

    private fun IsoDep.apdu(hex: String): ByteArray? {
        var r = transceive(hex.bytes())
        if (r.size == 2 && r[0] == 0x6c.toByte()) r = transceive(hex.bytes().also { it[it.size - 1] = r[1] })
        var all = r
        while (all.size >= 2 && all[all.size - 2] == 0x61.toByte()) {
            val more = transceive(byteArrayOf(0, 0xc0.toByte(), 0, 0, all.last()))
            all = all.copyOf(all.size - 2) + more
        }
        if (all.size < 2 || all[all.size - 2] != 0x90.toByte() || all.last() != 0.toByte()) return null
        return all.copyOf(all.size - 2)
    }

    // FeliCa: Suica and its family, Octopus.

    private fun felica() = NfcF.get(tag).open { card ->
        card.timeout = 600
        val first = tag.id
        val told = try {
            card.command(0x0c, first)?.let { r -> List(r[0].toInt() and 0xff) { r.word(1 + it * 2) } }
        } catch (e: java.io.IOException) {
            null // The oldest Octopus cards do not know this question.
        }
        val systems = told ?: listOfNotNull(card.systemCode?.word(0))
        out["felica"] = systems.mapIndexed { i, code ->
            val id = first.clone().also { it[0] = (it[0].toInt() and 0x0f or (i shl 4)).toByte() }
            val services = ArrayList<Int>()
            val blocks = HashMap<String, List<String>>()
            if (code == 0x0003) {
                var n = 1
                while (n < 160) {
                    val r = card.command(0x0a, id, byteArrayOf(n.toByte(), (n shr 8).toByte())) ?: break
                    if (r.size >= 2 && r[0] == 0xff.toByte() && r[1] == 0xff.toByte()) break
                    if (r.size == 2) services += (r[1].toInt() and 0xff shl 8) or (r[0].toInt() and 0xff)
                    n++
                }
            }
            for ((service, most) in FELICA[code].orEmpty()) {
                val all = ArrayList<String>()
                var at = 0
                while (at < most) {
                    val want = minOf(4, most - at)
                    var list = byteArrayOf(1, service.toByte(), (service shr 8).toByte(), want.toByte())
                    for (b in at until at + want) list += byteArrayOf(0x80.toByte(), b.toByte())
                    val r = card.command(0x06, id, list) ?: break
                    if (r.size < 3 || r[0] != 0.toByte()) break
                    r.drop(3).chunked(16).filter { it.size == 16 }.forEach { all += it.toByteArray().hex() }
                    at += want
                }
                if (all.isNotEmpty()) blocks["%04x".format(service)] = all
            }
            mapOf("code" to code, "services" to services, "blocks" to blocks)
        }
    }

    private fun NfcF.command(code: Int, id: ByteArray, data: ByteArray = ByteArray(0)): ByteArray? {
        val body = byteArrayOf(code.toByte()) + id + data
        val r = transceive(byteArrayOf((body.size + 1).toByte()) + body)
        if (r.size < 10 || (r[1].toInt() and 0xff) != code + 1) return null
        return r.copyOfRange(10, r.size)
    }

    // Tags: NTAG, Ultralight, ISO 15693, MIFARE Classic.

    private fun type2() {
        var version: ByteArray? = null
        NfcA.get(tag).open { version = it.transceive(byteArrayOf(0x60)).takeIf { r -> r.size == 8 } }
        version?.let { out["version"] = it.hex() }
        if (deep) NfcA.get(tag).open { card ->
            val pages = when (version?.get(6)?.toInt()) { 0x0b -> 20; 0x0e -> 41; 0x0f -> 45; 0x11 -> 135; 0x13 -> 231; else -> 16 }
            var all = ByteArray(0)
            try {
                for (page in 0 until pages step 4) {
                    val r = card.transceive(byteArrayOf(0x30, page.toByte()))
                    if (r.size != 16) break
                    all += r.copyOf(minOf(16, (pages - page) * 4))
                }
            } finally {
                if (all.isNotEmpty()) out["memory"] = mapOf("size" to 4, "data" to all.hex())
            }
        }
    }

    private fun vicinity() = NfcV.get(tag).open { card ->
        val info = card.transceive(byteArrayOf(0x02, 0x2b))
        if (info.isEmpty() || info[0].toInt() and 1 != 0) return@open
        out["vInfo"] = info.hex()
        if (!deep) return@open
        var all = ByteArray(0)
        var size = 4
        try {
            for (block in 0 until 64) {
                val r = card.transceive(byteArrayOf(0x02, 0x20, block.toByte()))
                if (r.size < 2 || r[0].toInt() and 1 != 0) break
                size = r.size - 1
                all += r.copyOfRange(1, r.size)
            }
        } finally {
            if (all.isNotEmpty()) out["memory"] = mapOf("size" to size, "data" to all.hex())
        }
    }

    private fun classic() = MifareClassic.get(tag).open { card ->
        var open = 0
        if (deep) for (sector in 0 until card.sectorCount) {
            // The keys that every blank card leaves the factory with. A sector that has its own key stays closed.
            if (card.authenticateSectorWithKeyA(sector, MifareClassic.KEY_DEFAULT) ||
                card.authenticateSectorWithKeyA(sector, MifareClassic.KEY_NFC_FORUM) ||
                card.authenticateSectorWithKeyA(sector, MifareClassic.KEY_MIFARE_APPLICATION_DIRECTORY)
            ) open++
        }
        out["classic"] = mapOf("size" to card.size, "sectors" to card.sectorCount, "open" to if (deep) open else null)
    }

    companion object {
        private val KOREAN = listOf("d4100000030001", "d4100000140001", "d4100000300001", "d4106509900020")
        private const val UNION = "a000000632010105"
        private val OPEN_FILES = mapOf("314553" to listOf(7), "9011f2" to listOf(1, 2, 4, 8, 14))
        private val FELICA = mapOf(
            0x0003 to listOf(0x090f to 20),
            0x8008 to listOf(0x0117 to 1),
            0x8005 to listOf(0x0118 to 1),
        )

        private fun size(hex: String) = "%02x".format(hex.length / 2)
    }
}
