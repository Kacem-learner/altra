package com.altra.altra

import android.content.ComponentName
import android.content.Intent
import android.os.Bundle
import android.service.quicksettings.TileService
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth for the biometric prompt.
class MainActivity : FlutterFragmentActivity() {
    /** Page from the launcher shortcut or widget, waiting for the app to ask. */
    private var pendingRoute: String? = null
    private var launchChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) pendingRoute = routeOf(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val route = routeOf(intent) ?: return
        val channel = launchChannel
        if (channel != null) channel.invokeMethod("open", route) else pendingRoute = route
    }

    /** altra://app/quick -> /quick. The app checks the page against its own list. */
    private fun routeOf(intent: Intent?): String? {
        val data = intent?.data ?: return null
        return if (data.scheme == "altra" && data.host == "app") data.path else null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        launchChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "altra/launch").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(pendingRoute)
                    pendingRoute = null
                } else {
                    result.notImplemented()
                }
            }
        }
        // Quick-entry settings from the app (quick_entry_bridge.dart), stored
        // for the home-screen widget and the Quick Settings tile.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "altra/quick_entry")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sync" -> {
                        val json = call.arguments as? String
                        if (json == null) {
                            result.error("bad_args", "Expected JSON", null)
                            return@setMethodCallHandler
                        }
                        QuickEntryStore.saveConfig(this, json)
                        AltraWidgetProvider.refreshAll(this)
                        TileService.requestListeningState(
                            this, ComponentName(this, QuickAddTileService::class.java),
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
