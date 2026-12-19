package za.co.fynboscreative.piggybank

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * AES-256-GCM for the notification queue at rest (F-04). On API 23+ the key
 * is created inside the Android Keystore and never leaves it. The sealed
 * form is `iv || ciphertext+tag`. Only [keystoreKey] touches Android types,
 * so [seal] and [open] run under plain JUnit with an ordinary AES key.
 */
object QueueCrypto {
    private const val TRANSFORM = "AES/GCM/NoPadding"
    private const val KEY_ALIAS = "piggybank_notification_queue"
    private const val IV_BYTES = 12
    private const val TAG_BITS = 128

    /**
     * The Keystore key, created on first use. Null below API 23, which has no
     * AES Keystore keys: the caller must then store nothing, rather than
     * write the queue in clear.
     */
    fun keystoreKey(): SecretKey? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return generator.generateKey()
    }

    /** A fresh random IV per call; the key is never reused with a fixed IV. */
    fun seal(plain: ByteArray, key: SecretKey): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORM)
        cipher.init(Cipher.ENCRYPT_MODE, key)
        return cipher.iv + cipher.doFinal(plain)
    }

    /** Null when the input is too short, the key is wrong, or the bytes were altered. */
    fun open(sealed: ByteArray, key: SecretKey): ByteArray? {
        if (sealed.size <= IV_BYTES) return null
        return try {
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, sealed.copyOfRange(0, IV_BYTES)))
            cipher.doFinal(sealed, IV_BYTES, sealed.size - IV_BYTES)
        } catch (e: GeneralSecurityException) {
            null
        }
    }
}
