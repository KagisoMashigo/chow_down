package com.code_with_kakes.chow_down

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Passes on links and text shared to Chow Down from other apps. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var waiting: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        waiting = sharedText(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chow_down/platform").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeShared" -> result.success(waiting.also { waiting = null })
                    // Android has the share menu, and looking at the clipboard shows a warning.
                    "clipboardHasLink" -> result.success(false)
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        sharedText(intent)?.let { channel?.invokeMethod("shared", it) }
    }

    private fun sharedText(intent: Intent?): String? {
        // Reopening from recents replays the old intent, which would import it again.
        if (intent?.action != Intent.ACTION_SEND) return null
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)
    }
}
