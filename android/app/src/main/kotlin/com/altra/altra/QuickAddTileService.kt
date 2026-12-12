package com.altra.altra

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Quick Settings tile that opens the add-only quick-add screen. If the
 * person turned off "Show over lock screen", Android asks them to unlock
 * the phone first.
 */
class QuickAddTileService : TileService() {
    override fun onStartListening() {
        val config = QuickEntryStore.config(this)
        qsTile?.apply {
            state = if (config.enabled) Tile.STATE_INACTIVE else Tile.STATE_UNAVAILABLE
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                subtitle = if (config.enabled) "ALTRA" else "Off in ALTRA"
            }
            updateTile()
        }
    }

    override fun onClick() {
        val config = QuickEntryStore.config(this)
        if (!config.enabled) return
        if (isLocked && !config.lockScreen) {
            unlockAndRun { open(overLock = false) }
        } else {
            open(overLock = config.lockScreen)
        }
    }

    private fun open(overLock: Boolean) {
        val intent = Intent(this, QuickAddActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            .putExtra(QuickAddActivity.EXTRA_SHOW_WHEN_LOCKED, overLock)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val pending = PendingIntent.getActivity(
                this, if (overLock) 1 else 0, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            startActivityAndCollapse(pending)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
