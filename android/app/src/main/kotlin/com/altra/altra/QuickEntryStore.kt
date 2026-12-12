package com.altra.altra

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale
import java.util.UUID

/** One quick-entry category shown on the widget. Never includes amounts. */
data class QuickCategory(val id: Long, val name: String)

/**
 * Quick-entry settings sent by the Flutter app (quick_entry_bridge.dart).
 * Contains no balances or transaction details.
 */
data class QuickEntryConfig(
    val enabled: Boolean,
    val onboarded: Boolean,
    val lockScreen: Boolean,
    val type: String,
    val symbol: String,
    val categories: List<QuickCategory>,
) {
    val isIncome get() = type == "income"
}

/** Widget keypad state for one widget instance. */
data class WidgetEntry(
    val amount: String = "",
    val categoryId: Long = -1,
    val message: String? = null,
    val messageIsError: Boolean = false,
    /** Same key for retries of one entry, so it is never saved twice. */
    val entryKey: String? = null,
    val savingSince: Long = 0,
) {
    /** A save is running (a stale flag from a killed process is ignored). */
    val saving get() = savingSince > 0 && System.currentTimeMillis() - savingSince < 20_000
}

object QuickEntryStore {
    private const val PREFS = "altra_quick_entry"

    private fun prefs(c: Context): SharedPreferences =
        c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun saveConfig(c: Context, json: String) {
        prefs(c).edit().putString("config", json).apply()
    }

    fun config(c: Context): QuickEntryConfig {
        val raw = prefs(c).getString("config", null)
        val o = try {
            if (raw == null) JSONObject() else JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
        val cats = o.optJSONArray("categories")
        val list = buildList {
            if (cats != null) for (i in 0 until cats.length()) {
                val c = cats.optJSONObject(i) ?: continue
                add(QuickCategory(c.optLong("id"), c.optString("name")))
            }
        }
        return QuickEntryConfig(
            enabled = o.optBoolean("enabled", true),
            // Until the app has sent its settings, ask the person to open it.
            onboarded = o.optBoolean("onboarded", false),
            lockScreen = o.optBoolean("lockScreen", true),
            type = o.optString("type", "expense"),
            symbol = o.optString("symbol", "₱"),
            categories = list,
        )
    }

    fun entry(c: Context, widgetId: Int): WidgetEntry {
        val p = prefs(c)
        return WidgetEntry(
            amount = p.getString("w${widgetId}_amount", "") ?: "",
            categoryId = p.getLong("w${widgetId}_category", -1),
            message = p.getString("w${widgetId}_message", null),
            messageIsError = p.getBoolean("w${widgetId}_error", false),
            entryKey = p.getString("w${widgetId}_key", null),
            savingSince = p.getLong("w${widgetId}_saving", 0),
        )
    }

    fun putEntry(c: Context, widgetId: Int, e: WidgetEntry) {
        prefs(c).edit()
            .putString("w${widgetId}_amount", e.amount)
            .putLong("w${widgetId}_category", e.categoryId)
            .putString("w${widgetId}_message", e.message)
            .putBoolean("w${widgetId}_error", e.messageIsError)
            .putString("w${widgetId}_key", e.entryKey)
            .putLong("w${widgetId}_saving", e.savingSince)
            .commit()
    }

    fun clearEntry(c: Context, widgetId: Int) {
        val edit = prefs(c).edit()
        for (k in listOf("amount", "category", "message", "error", "key", "saving")) {
            edit.remove("w${widgetId}_$k")
        }
        edit.apply()
    }

    fun newKey(): String = UUID.randomUUID().toString().replace("-", "")
}

/**
 * Keypad editing, matching the app's AmountEntry rules: up to nine whole
 * digits and two decimals. The app validates again when saving.
 */
object AmountKeys {
    private val valid = Regex("""^\d{1,9}(\.\d{0,2})?$""")

    fun press(current: String, key: String): String = when (key) {
        "back" -> current.dropLast(1)
        "clear" -> ""
        "." -> when {
            current.contains('.') -> current
            current.isEmpty() -> "0."
            else -> "$current."
        }
        else -> {
            if (key.length != 1 || !key[0].isDigit()) current
            else {
                val next = if (current == "0") key else current + key
                if (valid.matches(next)) next else current
            }
        }
    }

    fun display(current: String): String {
        if (current.isEmpty()) return "0"
        val parts = current.split('.')
        val grouped = DecimalFormat("#,##0", DecimalFormatSymbols(Locale.US))
            .format(parts[0].toLong())
        return if (parts.size > 1) "$grouped.${parts[1]}" else grouped
    }
}
