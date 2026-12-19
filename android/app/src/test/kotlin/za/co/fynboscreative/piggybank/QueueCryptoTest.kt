package za.co.fynboscreative.piggybank

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

// The seal/open pair behind the at-rest queue (F-04). Uses an ordinary AES key,
// since the Android Keystore is not available on the JVM.
class QueueCryptoTest {
    private val plain = """[{"source_ref":"za.co.fnb","raw_text":"You spent R150.00"}]""".toByteArray(Charsets.UTF_8)

    private fun newKey(): SecretKey = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()

    @Test
    fun roundTripRestoresThePlaintext() {
        val key = newKey()
        assertArrayEquals(plain, QueueCrypto.open(QueueCrypto.seal(plain, key), key))
    }

    @Test
    fun sealedBytesDoNotContainTheAmount() {
        val sealed = QueueCrypto.seal(plain, newKey())
        assertFalse(String(sealed, Charsets.ISO_8859_1).contains("R150.00"))
    }

    @Test
    fun eachSealUsesAFreshIv() {
        val key = newKey()
        assertFalse(QueueCrypto.seal(plain, key).contentEquals(QueueCrypto.seal(plain, key)))
    }

    @Test
    fun wrongKeyIsRejected() = assertNull(QueueCrypto.open(QueueCrypto.seal(plain, newKey()), newKey()))

    @Test
    fun alteredBytesAreRejected() {
        val key = newKey()
        val sealed = QueueCrypto.seal(plain, key)
        sealed[sealed.size - 1] = (sealed[sealed.size - 1] + 1).toByte()
        assertNull(QueueCrypto.open(sealed, key))
    }

    @Test
    fun truncatedInputIsRejected() = assertNull(QueueCrypto.open(ByteArray(5), newKey()))
}
