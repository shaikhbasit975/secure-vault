package com.securevault.secure_vault

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.Build
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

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
                if (call.method == "getSigningInfo") {
                    result.success(signingInfo())
                    return@setMethodCallHandler
                }
                if (call.method == "diagnose") {
                    runDiagnostics(result)
                    return@setMethodCallHandler
                }
                if (call.method == "recognizeText") {
                    recognizeText(call.argument<ByteArray>("bytes"), result)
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
                        startScanner(call.argument<Int>("pageLimit") ?: 10, call.argument<Boolean>("enhance") ?: false)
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
    private fun startScanner(pageLimit: Int, enhance: Boolean) {
        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(true)
            .setPageLimit(pageLimit)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            // Enhance off: BASE = crop and rotate only, no filters or clean-up.
            .setScannerMode(
                if (enhance) GmsDocumentScannerOptions.SCANNER_MODE_FULL
                else GmsDocumentScannerOptions.SCANNER_MODE_BASE
            )
            .build()
        GmsDocumentScanning.getClient(options)
            .getStartScanIntent(this)
            .addOnSuccessListener { sender ->
                try {
                    startIntentSenderForResult(sender, requestScan, null, 0, 0, 0)
                } catch (e: Exception) {
                    failPending("scanner_unavailable", describe(e))
                }
            }
            .addOnFailureListener { e ->
                failPending("scanner_unavailable", describe(e))
            }
    }

    /** Certificate fingerprints of the installed app (needed for Google sign-in). */
    @Suppress("DEPRECATION")
    private fun signingInfo(): HashMap<String, String> {
        val info = hashMapOf("package" to packageName, "sha1" to "", "sha256" to "")
        try {
            val bytes: ByteArray? = if (Build.VERSION.SDK_INT >= 28) {
                val pkg = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                pkg.signingInfo?.apkContentsSigners?.firstOrNull()?.toByteArray()
            } else {
                val pkg = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                pkg.signatures?.firstOrNull()?.toByteArray()
            }
            if (bytes != null) {
                info["sha1"] = fingerprint("SHA-1", bytes)
                info["sha256"] = fingerprint("SHA-256", bytes)
            }
        } catch (e: Exception) {
            // Leave the fingerprints empty.
        }
        return info
    }

    /** "ExceptionName: message @ frame <- frame" (first frames only). */
    private fun describe(e: Throwable): String {
        val frames = e.stackTrace.take(3).joinToString(" <- ") { "${it.className.substringAfterLast('.')}.${it.methodName}" }
        return "${e.javaClass.simpleName}: ${e.message} @ $frames"
    }

    private fun fingerprint(algorithm: String, bytes: ByteArray): String =
        MessageDigest.getInstance(algorithm).digest(bytes).joinToString(":") { "%02X".format(it) }

    /** Checks Google Play services, the document scanner and the OCR module. */
    private fun runDiagnostics(result: MethodChannel.Result) {
        val report = ConcurrentHashMap<String, String>()
        report["device"] = "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})"

        val availability = GoogleApiAvailability.getInstance()
        val code = availability.isGooglePlayServicesAvailable(this)
        report["playServices"] = if (code == ConnectionResult.SUCCESS) {
            "OK"
        } else {
            "PROBLEM: ${availability.getErrorString(code)} (code $code)"
        }

        val remaining = AtomicInteger(2)
        fun finish() {
            if (remaining.decrementAndGet() == 0) {
                runOnUiThread { result.success(HashMap(report)) }
            }
        }

        try {
            val options = GmsDocumentScannerOptions.Builder()
                .setPageLimit(1)
                .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
                .build()
            GmsDocumentScanning.getClient(options)
                .getStartScanIntent(this)
                .addOnSuccessListener {
                    report["scanner"] = "OK"
                    finish()
                }
                .addOnFailureListener { e ->
                    report["scanner"] = "FAILED: ${describe(e)}"
                    finish()
                }
        } catch (e: Exception) {
            report["scanner"] = "FAILED: ${describe(e)}"
            finish()
        }

        try {
            val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
            bitmap.eraseColor(Color.WHITE)
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            recognizer.process(InputImage.fromBitmap(bitmap, 0))
                .addOnSuccessListener {
                    report["ocr"] = "OK"
                    recognizer.close()
                    bitmap.recycle()
                    finish()
                }
                .addOnFailureListener { e ->
                    report["ocr"] = "FAILED: ${describe(e)}"
                    recognizer.close()
                    bitmap.recycle()
                    finish()
                }
        } catch (e: Exception) {
            report["ocr"] = "FAILED: ${describe(e)}"
            finish()
        }
    }

    private fun failPending(code: String, message: String) {
        val result = pendingResult
        pendingResult = null
        result?.error(code, message, null)
    }

    /**
     * On-device OCR with ML Kit's *unbundled* text recognition (the model is
     * provided by Google Play services, so it does not enlarge the APK).
     * The picture stays in memory.
     */
    private fun recognizeText(bytes: ByteArray?, result: MethodChannel.Result) {
        if (bytes == null) {
            result.error("bad_args", "Missing image", null)
            return
        }
        Thread {
            try {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                var sample = 1
                val longest = maxOf(bounds.outWidth, bounds.outHeight)
                while (longest / sample > 2600) sample *= 2
                val options = BitmapFactory.Options().apply { inSampleSize = sample }
                val bitmap: Bitmap? = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
                if (bitmap == null) {
                    runOnUiThread { result.error("decode_failed", "Not a readable image", null) }
                    return@Thread
                }
                val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                recognizer.process(InputImage.fromBitmap(bitmap, 0))
                    .addOnSuccessListener { text ->
                        recognizer.close()
                        bitmap.recycle()
                        runOnUiThread { result.success(text.text) }
                    }
                    .addOnFailureListener {
                        recognizer.close()
                        bitmap.recycle()
                        runOnUiThread {
                            result.error("ocr_failed", "Text recognition is not available yet", null)
                        }
                    }
            } catch (e: Exception) {
                runOnUiThread { result.error("ocr_failed", "Text recognition failed", null) }
            }
        }.start()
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
