package com.altra.altra

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews

/**
 * Home-screen quick-entry widget: amount keypad, quick categories and Save.
 * It shows no balances. Saving runs the app's Dart save code through
 * [WidgetSaver], so widget entries land in the same database as the app's.
 */
class AltraWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) render(context, manager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle,
    ) {
        render(context, manager, id)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        for (id in ids) QuickEntryStore.clearEntry(context, id)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val id = intent.getIntExtra(EXTRA_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return
        val entry = QuickEntryStore.entry(context, id)
        when (intent.action) {
            ACTION_KEY -> {
                if (entry.saving) return
                val key = intent.getStringExtra(EXTRA_VALUE) ?: return
                val amount = AmountKeys.press(entry.amount, key)
                // A changed amount is a new entry.
                val newKey = if (amount != entry.amount) null else entry.entryKey
                update(context, id, entry.copy(amount = amount, message = null, entryKey = newKey))
            }
            ACTION_CATEGORY -> {
                if (entry.saving) return
                val cat = intent.getLongExtra(EXTRA_CATEGORY, -1)
                update(context, id, entry.copy(categoryId = cat, message = null, entryKey = null))
            }
            ACTION_SAVE -> save(context, id, entry)
        }
    }

    private fun update(context: Context, id: Int, entry: WidgetEntry) {
        QuickEntryStore.putEntry(context, id, entry)
        render(context, AppWidgetManager.getInstance(context), id)
    }

    private fun save(context: Context, id: Int, entry: WidgetEntry) {
        if (entry.saving) return // a save for this entry is already running
        // A second tap that lands after a save finished: keep its confirmation.
        if (entry.amount.isEmpty() && entry.message != null && !entry.messageIsError) return
        val config = QuickEntryStore.config(context)
        // Quick prompts so a Save tap without input doesn't start the engine;
        // the app validates the entry again when saving.
        val prompt = when {
            entry.amount.isEmpty() -> "Enter an amount"
            config.categories.none { it.id == entry.categoryId } -> "Choose a category"
            else -> null
        }
        if (prompt != null) {
            update(context, id, entry.copy(message = prompt, messageIsError = true))
            return
        }
        val key = entry.entryKey ?: QuickEntryStore.newKey()
        update(
            context, id,
            entry.copy(
                entryKey = key, savingSince = System.currentTimeMillis(),
                message = "Saving…", messageIsError = false,
            ),
        )
        val pending = goAsync()
        val request = mapOf(
            "amount" to entry.amount,
            "type" to config.type,
            "categoryId" to entry.categoryId,
            "entryKey" to key,
        )
        WidgetSaver.save(context, request) { result ->
            try {
                val current = QuickEntryStore.entry(context, id)
                val ok = result?.get("ok") == true
                val message = result?.get("message") as? String
                    ?: "Couldn't save. Please try again."
                (result?.get("config") as? Map<*, *>)?.let { cfg ->
                    QuickEntryStore.saveConfig(context, org.json.JSONObject(cfg).toString())
                }
                val next = if (ok) {
                    // Saved: clear the amount for the next entry.
                    current.copy(
                        amount = "", entryKey = null, savingSince = 0,
                        message = message, messageIsError = false,
                    )
                } else {
                    // Keep the key so a retry of this entry can't duplicate it.
                    current.copy(savingSince = 0, message = message, messageIsError = true)
                }
                QuickEntryStore.putEntry(context, id, next)
                refreshAll(context)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        const val ACTION_KEY = "com.altra.altra.widget.KEY"
        const val ACTION_CATEGORY = "com.altra.altra.widget.CATEGORY"
        const val ACTION_SAVE = "com.altra.altra.widget.SAVE"
        private const val EXTRA_ID = "widget_id"
        private const val EXTRA_VALUE = "value"
        private const val EXTRA_CATEGORY = "category"

        /** Below this height (dp) the widget shows its compact layout. */
        private const val FULL_MIN_HEIGHT_DP = 270

        private val KEYS = listOf(
            R.id.key_1 to "1", R.id.key_2 to "2", R.id.key_3 to "3",
            R.id.key_4 to "4", R.id.key_5 to "5", R.id.key_6 to "6",
            R.id.key_7 to "7", R.id.key_8 to "8", R.id.key_9 to "9",
            R.id.key_0 to "0", R.id.key_dot to ".", R.id.key_back to "back",
            R.id.key_clear to "clear",
        )
        private val CHIPS = listOf(R.id.chip_0, R.id.chip_1, R.id.chip_2, R.id.chip_3)

        /** Redraws every ALTRA widget (after the app's settings change). */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, AltraWidgetProvider::class.java))
            for (id in ids) render(context, manager, id)
        }

        fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val config = QuickEntryStore.config(context)
            val options = manager.getAppWidgetOptions(id)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
                .takeIf { it > 0 } ?: options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            val full = height == 0 || height >= FULL_MIN_HEIGHT_DP
            val views = if (!config.onboarded || !config.enabled || !full) {
                compact(context, id, config)
            } else {
                fullViews(context, id, config, QuickEntryStore.entry(context, id))
            }
            manager.updateAppWidget(id, views)
        }

        private fun compact(context: Context, id: Int, config: QuickEntryConfig): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.altra_widget_compact)
            val (title, action) = when {
                !config.onboarded -> "Finish setting up ALTRA" to null
                !config.enabled -> "Quick entry is off" to null
                else -> "ALTRA" to (if (config.isIncome) "Add income" else "Add expense")
            }
            v.setTextViewText(R.id.compact_title, title)
            if (action == null) {
                v.setViewVisibility(R.id.compact_add, View.GONE)
            } else {
                v.setViewVisibility(R.id.compact_add, View.VISIBLE)
                v.setTextViewText(R.id.compact_add, action)
                val quick = Intent(context, QuickAddActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                    .putExtra(QuickAddActivity.EXTRA_SHOW_WHEN_LOCKED, false)
                v.setOnClickPendingIntent(
                    R.id.compact_add,
                    PendingIntent.getActivity(
                        context, id * 100 + 90, quick,
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                    ),
                )
            }
            v.setOnClickPendingIntent(R.id.compact_open, openApp(context, id, null))
            return v
        }

        private fun fullViews(
            context: Context, id: Int, config: QuickEntryConfig, entry: WidgetEntry,
        ): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.altra_widget)
            val title = entry.message ?: if (config.isIncome) "Add income" else "Add expense"
            v.setTextViewText(R.id.widget_title, title)
            v.setTextColor(
                R.id.widget_title,
                context.getColor(
                    when {
                        entry.message == null -> R.color.altra_champagne
                        entry.messageIsError -> R.color.altra_expense
                        else -> R.color.altra_gold
                    }
                ),
            )
            v.setTextViewText(R.id.widget_symbol, config.symbol)
            v.setTextViewText(R.id.widget_amount, AmountKeys.display(entry.amount))
            v.setTextColor(
                R.id.widget_amount,
                context.getColor(if (entry.amount.isEmpty()) R.color.altra_muted else R.color.altra_text),
            )
            v.setContentDescription(
                R.id.widget_amount, "Amount ${config.symbol}${AmountKeys.display(entry.amount)}",
            )
            for ((i, chipId) in CHIPS.withIndex()) {
                val cat = config.categories.getOrNull(i)
                if (cat == null) {
                    v.setViewVisibility(chipId, View.INVISIBLE)
                    continue
                }
                val selected = cat.id == entry.categoryId
                v.setViewVisibility(chipId, View.VISIBLE)
                v.setTextViewText(chipId, cat.name)
                v.setInt(
                    chipId, "setBackgroundResource",
                    if (selected) R.drawable.widget_chip_selected else R.drawable.widget_chip,
                )
                v.setTextColor(
                    chipId,
                    context.getColor(if (selected) R.color.altra_on_gold else R.color.altra_champagne),
                )
                v.setContentDescription(chipId, "${cat.name}${if (selected) ", selected" else ""}")
                v.setOnClickPendingIntent(
                    chipId,
                    broadcast(context, id, ACTION_CATEGORY, "cat$i", 40 + i) {
                        putExtra(EXTRA_CATEGORY, cat.id)
                    },
                )
            }
            for ((i, pair) in KEYS.withIndex()) {
                val (viewId, key) = pair
                v.setOnClickPendingIntent(
                    viewId,
                    broadcast(context, id, ACTION_KEY, key, i) { putExtra(EXTRA_VALUE, key) },
                )
            }
            v.setTextViewText(
                R.id.widget_save,
                if (entry.saving) "Saving…" else if (config.isIncome) "Save income" else "Save expense",
            )
            v.setOnClickPendingIntent(
                R.id.widget_save, broadcast(context, id, ACTION_SAVE, "save", 60) {},
            )
            v.setOnClickPendingIntent(R.id.widget_open, openApp(context, id, "altra://app/tx/new"))
            return v
        }

        private fun broadcast(
            context: Context, id: Int, action: String, tag: String, code: Int,
            extras: Intent.() -> Unit,
        ): PendingIntent {
            val intent = Intent(context, AltraWidgetProvider::class.java)
                .setAction(action)
                // Distinct data so each button keeps its own PendingIntent.
                .setData(Uri.parse("altra-widget://$id/$tag"))
                .putExtra(EXTRA_ID, id)
                .apply(extras)
            return PendingIntent.getBroadcast(
                context, id * 100 + code, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        /** Opens ALTRA (behind its PIN lock, if set), optionally at [link]. */
        private fun openApp(context: Context, id: Int, link: String?): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            if (link != null) intent.setAction(Intent.ACTION_VIEW).setData(Uri.parse(link))
            return PendingIntent.getActivity(
                context, id * 100 + if (link == null) 91 else 92, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
    }
}
