package com.altra.altra

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Saves a widget entry by running ALTRA's own Dart code (`widgetSaveMain`)
 * in a short-lived background Flutter engine. The transaction goes through
 * the same TransactionEntryService and database as the app; there is no
 * separate saving logic here.
 */
object WidgetSaver {
    private const val TAG = "AltraWidget"
    private const val TIMEOUT_MS = 9_000L

    /** [done] runs on the main thread with the result map, or null on failure. */
    fun save(context: Context, request: Map<String, Any?>, done: (Map<*, *>?) -> Unit) {
        val app = context.applicationContext
        val main = Handler(Looper.getMainLooper())
        main.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(app)
                loader.ensureInitializationCompleteAsync(app, null, main) {
                    run(app, loader.findAppBundlePath(), request, main, done)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Could not start Flutter", e)
                done(null)
            }
        }
    }

    private fun run(
        app: Context,
        bundlePath: String,
        request: Map<String, Any?>,
        main: Handler,
        done: (Map<*, *>?) -> Unit,
    ) {
        val engine = FlutterEngine(app)
        var finished = false
        fun finish(result: Map<*, *>?) {
            if (finished) return
            finished = true
            done(result)
            main.post { engine.destroy() }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "altra/widget_save")
            .setMethodCallHandler { call, res ->
                when (call.method) {
                    "request" -> res.success(request)
                    "result" -> {
                        res.success(null)
                        finish(call.arguments as? Map<*, *>)
                    }
                    else -> res.notImplemented()
                }
            }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(bundlePath, "widgetSaveMain")
        )
        main.postDelayed({
            if (!finished) Log.w(TAG, "Widget save timed out")
            finish(null)
        }, TIMEOUT_MS)
    }
}
