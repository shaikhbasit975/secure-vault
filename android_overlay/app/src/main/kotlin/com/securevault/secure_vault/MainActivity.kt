package com.securevault.secure_vault

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * FlutterFragmentActivity is required by local_auth (biometric prompt).
 *
 * - FLAG_SECURE blocks screenshots, screen recording and the recent-apps
 *   thumbnail for the whole app.
 * - A small method channel saves/opens backup files and pictures through the
 *   Storage Access Framework, so no storage permission is needed.
 * - Document scanning uses Google's ML Kit Document Scanner (Play services):
 *   camera, edge detection, crop and clean-up all run on the device, and the
 *   app needs no CAMERA permission.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "securevault/files"
    private val requestSave = 7101
    private val requestOpen = 7102
    private val requestPickImages = 7103
    private val requestSaveBytes = 7104
    private val requestScan = 7105
    private val maxReadBytes = 40 * 1024 * 1024

    private var pendingResult: MethodChannel.Result? = null
    private var pendingText: String? = null
    private var pendingBytes: ByteArray? = null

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
                if (call.method == "readUri") {
                    readUri(call.argument<String>("uri"), result)
                    return@setMethodCallHandler
                }
                if (call.method == "deleteUri") {
                    deleteUri(call.argument<String>("uri"))
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (pendingResult != null) {
                    result.error("busy", "Another file operation is in progress", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "saveText" -> {
                        val text = call.argument<String>("text")
                        if (text == null) {
                            result.error("bad_args", "Missing text", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingText = text
                        launch(
                            Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/octet-stream"
                                putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "backup.svault")
                            },
                            requestSave
                        )
                    }
                    "openText" -> {
                        pendingResult = result
                        launch(
                            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                            },
                            requestOpen
                        )
                    }
                    "pickImages" -> {
                        pendingResult = result
                        launch(
                            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "image/*"
                                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                            },
                            requestPickImages
                        )
                    }
                    "scanDocument" -> {
                        pendingResult = result
                        startScanner(call.argument<Int>("pageLimit") ?: 10)
                    }
                    "saveBytes" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("bad_args", "Missing bytes", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingBytes = bytes
                        launch(
                            Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = call.argument<String>("mime") ?: "image/*"
                                putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "image")
                            },
                            requestSaveBytes
                        )
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun launch(intent: Intent, code: Int) {
        startActivityForResult(intent, code)
    }

    @Suppress("DEPRECATION")
    private fun startScanner(pageLimit: Int) {
        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(true)
            .setPageLimit(pageLimit)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            .build()
        GmsDocumentScanning.getClient(options)
            .getStartScanIntent(this)
            .addOnSuccessListener { sender ->
                try {
                    startIntentSenderForResult(sender, requestScan, null, 0, 0, 0)
                } catch (e: Exception) {
                    failPending("scanner_unavailable", "The document scanner could not be started")
                }
            }
            .addOnFailureListener {
                failPending("scanner_unavailable", "The document scanner is not available on this device")
            }
    }

    private fun failPending(code: String, message: String) {
        val result = pendingResult
        pendingResult = null
        result?.error(code, message, null)
    }

    /** Overwrites and deletes a temporary scan file left by the scanner. */
    private fun deleteUri(uriString: String?) {
        if (uriString == null) return
        try {
            val uri = Uri.parse(uriString)
            if (uri.scheme == "file") {
                val file = File(uri.path ?: return)
                if (file.exists()) {
                    file.writeBytes(ByteArray(file.length().toInt()))
                    file.delete()
                }
            } else {
                contentResolver.delete(uri, null, null)
            }
        } catch (e: Exception) {
            // Best effort clean-up.
        }
    }

    /** Reads one picked picture off the main thread. */
    private fun readUri(uriString: String?, result: MethodChannel.Result) {
        if (uriString == null) {
            result.error("bad_args", "Missing uri", null)
            return
        }
        Thread {
            try {
                val bytes = contentResolver.openInputStream(Uri.parse(uriString))?.use { it.readBytes() }
                runOnUiThread {
                    if (bytes == null || bytes.size > maxReadBytes) {
                        result.error("read_failed", "Could not read the selected file", null)
                    } else {
                        result.success(bytes)
                    }
                }
            } catch (e: Exception) {
                runOnUiThread { result.error("read_failed", "Could not read the selected file", null) }
            }
        }.start()
    }

    private fun describe(uri: Uri, fallbackName: String = "image"): HashMap<String, Any?> {
        var name = fallbackName
        var size = 0L
        if (uri.scheme == "file") {
            size = File(uri.path ?: "").length()
        }
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameIndex >= 0) name = cursor.getString(nameIndex) ?: name
                if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) size = cursor.getLong(sizeIndex)
            }
        }
        return hashMapOf(
            "uri" to uri.toString(),
            "name" to name,
            "mime" to (if (uri.scheme == "file") "image/jpeg" else (contentResolver.getType(uri) ?: "image/*")),
            "size" to size
        )
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val ours = requestCode == requestSave || requestCode == requestOpen ||
            requestCode == requestPickImages || requestCode == requestSaveBytes ||
            requestCode == requestScan
        if (!ours) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingResult
        val text = pendingText
        val bytes = pendingBytes
        pendingResult = null
        pendingText = null
        pendingBytes = null
        if (result == null) return

        val cancelled = resultCode != Activity.RESULT_OK || data == null
        if (cancelled) {
            when (requestCode) {
                requestSave, requestSaveBytes -> result.success(false)
                requestPickImages, requestScan -> result.success(ArrayList<Any>())
                else -> result.success(null)
            }
            return
        }
        try {
            when (requestCode) {
                requestSave -> {
                    val uri = data!!.data!!
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write((text ?: "").toByteArray(Charsets.UTF_8)) }
                    result.success(true)
                }
                requestSaveBytes -> {
                    val uri = data!!.data!!
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes ?: ByteArray(0)) }
                    result.success(true)
                }
                requestOpen -> {
                    val uri = data!!.data!!
                    val read = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    if (read == null || read.size > maxReadBytes) {
                        result.error("read_failed", "Could not read the selected file", null)
                    } else {
                        result.success(String(read, Charsets.UTF_8))
                    }
                }
                requestScan -> {
                    val scan = GmsDocumentScanningResult.fromActivityResultIntent(data)
                    val list = ArrayList<HashMap<String, Any?>>()
                    scan?.pages?.forEachIndexed { index, page ->
                        list.add(describe(page.imageUri, "scan_page_${index + 1}.jpg"))
                    }
                    result.success(list)
                }
                requestPickImages -> {
                    val list = ArrayList<HashMap<String, Any?>>()
                    val clip = data!!.clipData
                    if (clip != null) {
                        for (i in 0 until clip.itemCount) list.add(describe(clip.getItemAt(i).uri))
                    } else if (data.data != null) {
                        list.add(describe(data.data!!))
                    }
                    result.success(list)
                }
            }
        } catch (e: Exception) {
            result.error("io_error", "File operation failed", null)
        }
    }
}
