package com.code_with_kakes.chow_down

import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.IntentCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Passes on links, text and documents shared to Chow Down from other apps. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var waiting: Intent? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        waiting = intent
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chow_down/platform").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeShared" -> {
                        readShared(waiting) { result.success(it) }
                        waiting = null
                    }
                    // Android has the share menu, and looking at the clipboard shows a warning.
                    "clipboardHasLink" -> result.success(false)
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readShared(intent) { if (it != null) channel?.invokeMethod("shared", it) }
    }

    /** Text as it is, or where a copy of a file was put and what the file is called. */
    private fun readShared(intent: Intent?, done: (Any?) -> Unit) {
        // Reopening from recents replays the old intent, which would import it again.
        if (intent?.action != Intent.ACTION_SEND ||
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        ) {
            return done(null)
        }
        val file = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
        // Only what another app offers. A path could point at this app's own files.
        if (file == null || file.scheme != ContentResolver.SCHEME_CONTENT) {
            return done(intent.getStringExtra(Intent.EXTRA_TEXT))
        }
        thread {
            // With no copy to read, the app says so.
            val copy = runCatching { copyOf(file) }.getOrDefault(mapOf("path" to "", "name" to ""))
            runOnUiThread { done(copy) }
        }
    }

    private fun copyOf(uri: Uri): Map<String, String> {
        val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        // Never written under the name it came with, which could be a path.
        val copy = File.createTempFile("shared", null, cacheDir)
        contentResolver.openInputStream(uri)!!.use { from ->
            copy.outputStream().use { to ->
                val buffer = ByteArray(64 * 1024)
                var total = 0L
                while (true) {
                    val read = from.read(buffer)
                    if (read < 0) break
                    total += read
                    to.write(buffer, 0, read)
                    // More than Dart will read, which then says so.
                    if (total > LIMIT) break
                }
            }
        }
        return mapOf("path" to copy.path, "name" to (name ?: ""))
    }

    private companion object {
        const val LIMIT = 60L * 1024 * 1024
    }
}
