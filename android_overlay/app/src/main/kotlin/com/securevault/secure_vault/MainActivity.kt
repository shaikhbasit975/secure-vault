package com.securevault.secure_vault

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * FlutterFragmentActivity is required by local_auth (biometric prompt).
 *
 * - FLAG_SECURE blocks screenshots, screen recording and the recent-apps
 *   thumbnail for the whole app.
 * - A tiny method channel saves/opens backup files through the Storage Access
 *   Framework, so no storage permission is needed.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "securevault/files"
    private val requestSave = 7101
    private val requestOpen = 7102
    private val maxReadBytes = 40 * 1024 * 1024

    private var pendingResult: MethodChannel.Result? = null
    private var pendingText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (pendingResult != null) {
                    result.error("busy", "Another file operation is in progress", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "saveText" -> {
                        val name = call.argument<String>("name") ?: "backup.svault"
                        val text = call.argument<String>("text")
                        if (text == null) {
                            result.error("bad_args", "Missing text", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingText = text
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/octet-stream"
                            putExtra(Intent.EXTRA_TITLE, name)
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, requestSave)
                    }
                    "openText" -> {
                        pendingResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, requestOpen)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != requestSave && requestCode != requestOpen) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingResult
        val text = pendingText
        pendingResult = null
        pendingText = null
        if (result == null) return

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            if (requestCode == requestSave) result.success(false) else result.success(null)
            return
        }
        try {
            if (requestCode == requestSave) {
                contentResolver.openOutputStream(uri, "wt")?.use { out ->
                    out.write((text ?: "").toByteArray(Charsets.UTF_8))
                }
                result.success(true)
            } else {
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (bytes == null || bytes.size > maxReadBytes) {
                    result.error("read_failed", "Could not read the selected file", null)
                } else {
                    result.success(String(bytes, Charsets.UTF_8))
                }
            }
        } catch (e: Exception) {
            result.error("io_error", "File operation failed", null)
        }
    }
}
