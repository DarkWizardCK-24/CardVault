package com.cardvaultt.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.view.WindowManager
import androidx.documentfile.provider.DocumentFile
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FlutterFragmentActivity is required by local_auth (biometric prompt).
class MainActivity : FlutterFragmentActivity() {
    private var pendingFolder: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // FLAG_SECURE: blocks screenshots, screen recording and the recents preview.
        MethodChannel(messenger, "cardvault/secure").setMethodCallHandler { call, result ->
            if (call.method == "setSecure") {
                val on = call.arguments as? Boolean ?: true
                runOnUiThread {
                    if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            } else result.notImplemented()
        }

        // On-device text recognition for card scanning (ML Kit bundled model: no network, no download).
        MethodChannel(messenger, "cardvault/ocr").setMethodCallHandler { call, result ->
            if (call.method != "recognize") return@setMethodCallHandler result.notImplemented()
            val path = call.argument<String>("path")
            if (path == null) return@setMethodCallHandler result.error("args", "path missing", null)
            try {
                val image = InputImage.fromFilePath(this, Uri.fromFile(File(path)))
                val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                recognizer.process(image)
                    .addOnSuccessListener { text -> result.success(text.text) }
                    .addOnFailureListener { e -> result.error("ocr", e.message, null) }
                    .addOnCompleteListener { recognizer.close() }
            } catch (e: Exception) {
                result.error("ocr", e.message, null)
            }
        }

        // Storage Access Framework: automatic backups into a folder the user picked.
        MethodChannel(messenger, "cardvault/saf").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "pickFolder" -> {
                        pendingFolder?.error("busy", "Another folder request is open", null)
                        pendingFolder = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                        )
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_FOLDER)
                    }
                    "write" -> {
                        val dir = tree(call.argument<String>("tree")!!)
                        val name = call.argument<String>("name")!!
                        val bytes = call.argument<ByteArray>("bytes")!!
                        dir.findFile(name)?.delete()
                        val file = dir.createFile("application/octet-stream", name)
                            ?: throw IllegalStateException("Cannot create file in the backup folder")
                        contentResolver.openOutputStream(file.uri, "w").use { out ->
                            out ?: throw IllegalStateException("Cannot write to the backup folder")
                            out.write(bytes)
                        }
                        result.success(file.name)
                    }
                    "list" -> {
                        val prefix = call.argument<String>("prefix") ?: ""
                        result.success(tree(call.argument<String>("tree")!!).listFiles()
                            .mapNotNull { it.name }.filter { it.startsWith(prefix) })
                    }
                    "delete" -> {
                        tree(call.argument<String>("tree")!!).findFile(call.argument<String>("name")!!)?.delete()
                        result.success(null)
                    }
                    "probe" -> {
                        val dir = tree(call.argument<String>("tree")!!)
                        val probe = dir.createFile("application/octet-stream", ".cardvault-probe")
                        val ok = probe != null && probe.canWrite()
                        probe?.delete()
                        result.success(ok && dir.canWrite())
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("saf", e.message, null)
            }
        }
    }

    private fun tree(uri: String): DocumentFile =
        DocumentFile.fromTreeUri(this, Uri.parse(uri)) ?: throw IllegalStateException("Backup folder not available")

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_FOLDER) return
        val r = pendingFolder ?: return
        pendingFolder = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return r.success(null)
        try {
            contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
        } catch (_: SecurityException) {
        }
        r.success(uri.toString())
    }

    companion object {
        private const val REQ_FOLDER = 4711
    }
}
