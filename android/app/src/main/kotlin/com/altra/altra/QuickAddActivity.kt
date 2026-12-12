package com.altra.altra

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

/**
 * Add-only entry screen opened from the Quick Settings tile or the compact
 * widget. When the person allows it, it can appear over the lock screen, so
 * its Dart entry point (`quickAddMain`) only records new transactions and
 * never shows balances or history.
 */
class QuickAddActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        val overLock = intent.getBooleanExtra(EXTRA_SHOW_WHEN_LOCKED, false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(overLock)
        } else if (overLock) {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED)
        }
        super.onCreate(savedInstanceState)
    }

    override fun getDartEntrypointFunctionName(): String = "quickAddMain"

    companion object {
        /** True only when the person allows quick add over the lock screen. */
        const val EXTRA_SHOW_WHEN_LOCKED = "show_when_locked"
    }
}
