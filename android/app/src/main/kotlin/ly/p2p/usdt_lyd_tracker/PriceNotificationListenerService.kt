package ly.p2p.usdt_lyd_tracker

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

class PriceNotificationListenerService : NotificationListenerService() {

    companion object {
        const val CHANNEL_NAME = "ly.p2p.usdt_lyd_tracker/price_notifications"
        private const val PREFS_NAME = "price_notif_buffer_prefs"
        private const val KEY_QUEUE = "queued_notifications"
        private const val MAX_QUEUE = 400

        private val WATCHED_PACKAGES = setOf(
            "dev.obj.alshasha",
            "com.whatsapp",
            "com.whatsapp.w4b",
            "org.telegram.messenger",
            "org.telegram.messenger.web",
            "org.thunderdog.challegram",
            "nekox.messenger",
            "ly.bekam",
            "com.bekam.app",
            "com.dollar2day.app"
        )

        private val PRICE_KEYWORDS = listOf(
            "دولار", "صك", "صكوك", "كاش", "موازي", "دينار", "المشير",
            "المركزي", "يورو", "ذهب", "فضة", "باوند", "تونسي", "مصري",
            "ليرة", "usdt", "lyd", "usd", "eur", "alshasha", "الشاشة"
        )

        @Volatile
        var onLiveNotification: ((Map<String, Any>) -> Unit)? = null

        private var lastHash: String = ""
        private var lastHashTs: Long = 0L

        fun isPermissionGranted(context: Context): Boolean {
            val flat = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            val target = ComponentName(context, PriceNotificationListenerService::class.java)
            val fullName = target.flattenToString()
            val shortName = target.flattenToShortString()
            return flat.split(":").any { it == fullName || it == shortName }
        }

        fun openPermissionSettings(context: Context) {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }

        @Synchronized
        fun enqueue(context: Context, item: Map<String, Any>) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
            val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
            val obj = JSONObject()
            for ((k, v) in item) {
                obj.put(k, v)
            }
            arr.put(obj)
            val trimmed = if (arr.length() > MAX_QUEUE) {
                val out = JSONArray()
                for (i in (arr.length() - MAX_QUEUE) until arr.length()) {
                    out.put(arr.get(i))
                }
                out
            } else {
                arr
            }
            prefs.edit().putString(KEY_QUEUE, trimmed.toString()).apply()
        }

        @Synchronized
        fun consumeBuffered(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
            prefs.edit().putString(KEY_QUEUE, "[]").apply()
            val arr = try { JSONArray(raw) } catch (_: Exception) { return emptyList() }
            val out = mutableListOf<Map<String, Any>>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                out.add(
                    mapOf(
                        "packageName" to obj.optString("packageName", ""),
                        "title" to obj.optString("title", ""),
                        "text" to obj.optString("text", ""),
                        "timestampMs" to obj.optLong("timestampMs", System.currentTimeMillis())
                    )
                )
            }
            return out
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg == applicationContext.packageName) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim() ?: ""
        val baseText = (if (bigText.isNotEmpty()) bigText else extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim()) ?: ""

        // Extract MessagingStyle lines (used by WhatsApp & Telegram group rooms)
        val extraMsgsText = StringBuilder()
        try {
            @Suppress("DEPRECATION")
            val msgParcelables = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            if (msgParcelables != null && msgParcelables.isNotEmpty()) {
                // Take the latest 5 messages in the notification bundle
                val start = maxOf(0, msgParcelables.size - 5)
                for (i in start until msgParcelables.size) {
                    val b = msgParcelables[i] as? android.os.Bundle ?: continue
                    val mText = b.getCharSequence("text")?.toString()?.trim() ?: ""
                    if (mText.isNotEmpty()) {
                        if (extraMsgsText.isNotEmpty()) extraMsgsText.append("\n")
                        extraMsgsText.append(mText)
                    }
                }
            }
        } catch (_: Exception) {}

        val text = when {
            extraMsgsText.isNotEmpty() -> extraMsgsText.toString()
            else -> baseText
        }
        if (title.isEmpty() && text.isEmpty()) return

        val combined = "$title\n$text"
        val lower = combined.lowercase()
        val hasDigit = combined.any { it.isDigit() || it in '٠'..'٩' }
        if (!hasDigit) return

        val isWatchedPkg = WATCHED_PACKAGES.contains(pkg)
        val hasKeyword = PRICE_KEYWORDS.any { lower.contains(it) }
        if (!isWatchedPkg && !hasKeyword) return
        if (isWatchedPkg && !hasKeyword) return

        val nowMs = if (sbn.postTime > 0) sbn.postTime else System.currentTimeMillis()
        val sig = "$pkg|$title|$text"
        if (sig == lastHash && (nowMs - lastHashTs) < 15_000L) return
        lastHash = sig
        lastHashTs = nowMs

        val payload = mapOf<String, Any>(
            "packageName" to pkg,
            "title" to title,
            "text" to text,
            "timestampMs" to nowMs
        )

        val liveCb = onLiveNotification
        if (liveCb != null) {
            try {
                liveCb(payload)
                return
            } catch (_: Exception) {
                // Fall back to persistent buffer if engine is detached.
            }
        }
        enqueue(applicationContext, payload)
    }
}
