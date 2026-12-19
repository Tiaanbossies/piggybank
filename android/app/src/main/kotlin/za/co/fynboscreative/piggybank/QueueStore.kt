package za.co.fynboscreative.piggybank

import android.content.SharedPreferences
import android.util.Base64
import org.json.JSONArray
import javax.crypto.SecretKey

/**
 * The notification queue and the signed-in user it belongs to (F-02, F-04).
 *
 * The owner is the backend user id, pushed down by Dart at sign-in and
 * cleared at sign-out. A change of owner wipes everything the phone holds
 * for the previous one, so one user's captured notifications never reach
 * another user's upload. The queue itself is sealed with [QueueCrypto], so
 * it is never on disk in clear.
 *
 * Only [wipeNeeded] and [ownerMatches] are pure, so the rules that decide
 * wiping and uploading are unit-tested on the JVM.
 */
object QueueStore {
    const val KEY_OWNER = "owner_user_id"
    const val KEY_QUEUE_SEALED = "queued_items_sealed"

    /** Plaintext queue from builds before encryption. Read once, then removed. */
    const val KEY_QUEUE_LEGACY_PLAIN = "queued_items"

    /** A stored owner is wiped when the next owner differs: sign-out (next null), a user switch, or unowned legacy items (stored null). */
    fun wipeNeeded(stored: String?, next: String?): Boolean = stored != next

    /** Reads and acks proceed only for the user the queue belongs to. */
    fun ownerMatches(stored: String?, requested: String?): Boolean = requested != null && stored == requested

    fun owner(prefs: SharedPreferences): String? = prefs.getString(KEY_OWNER, null)

    /** Sets, or on sign-out clears, the owner. A change wipes the queue, the allowlists, the seen senders and the trim count. */
    fun setOwner(prefs: SharedPreferences, next: String?) {
        if (!wipeNeeded(owner(prefs), next)) return
        val editor = prefs.edit()
            .remove(KEY_QUEUE_SEALED)
            .remove(KEY_QUEUE_LEGACY_PLAIN)
            .remove(DetectionNotificationListenerService.KEY_TRIMMED_TOTAL)
            .remove(DetectionNotificationListenerService.KEY_ALLOWLIST)
            .remove(DetectionNotificationListenerService.KEY_SENDER_ALLOWLIST)
            .remove(DetectionNotificationListenerService.KEY_SEEN_SENDERS)
        if (next == null) editor.remove(KEY_OWNER) else editor.putString(KEY_OWNER, next)
        editor.commit()
    }

    /**
     * The queue as JSON, never null. Without a Keystore key nothing can be
     * kept safely, so the queue is cleared rather than read in clear. A
     * plaintext queue from an older build is resealed here, once.
     */
    fun readQueue(prefs: SharedPreferences): JSONArray {
        val key = keyOrNull()
        if (key == null) {
            prefs.edit().remove(KEY_QUEUE_SEALED).remove(KEY_QUEUE_LEGACY_PLAIN).commit()
            return JSONArray()
        }
        prefs.getString(KEY_QUEUE_LEGACY_PLAIN, null)?.let { legacy ->
            val migrated = parse(legacy)
            writeQueue(prefs, migrated)
            return migrated
        }
        val sealed = prefs.getString(KEY_QUEUE_SEALED, null) ?: return JSONArray()
        val bytes = runCatching { Base64.decode(sealed, Base64.NO_WRAP) }.getOrNull() ?: return JSONArray()
        val plain = QueueCrypto.open(bytes, key) ?: return JSONArray()
        return parse(String(plain, Charsets.UTF_8))
    }

    /** False when there is no Keystore key, in which case nothing is stored. */
    fun writeQueue(prefs: SharedPreferences, queue: JSONArray): Boolean {
        val key = keyOrNull() ?: return false
        val sealed = QueueCrypto.seal(queue.toString().toByteArray(Charsets.UTF_8), key)
        return prefs.edit()
            .putString(KEY_QUEUE_SEALED, Base64.encodeToString(sealed, Base64.NO_WRAP))
            .remove(KEY_QUEUE_LEGACY_PLAIN)
            .commit()
    }

    private fun keyOrNull(): SecretKey? = runCatching { QueueCrypto.keystoreKey() }.getOrNull()

    private fun parse(json: String): JSONArray = runCatching { JSONArray(json) }.getOrElse { JSONArray() }
}
