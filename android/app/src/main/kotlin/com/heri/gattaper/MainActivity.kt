package com.heri.gattaper

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val code = 7301
    private var waiting: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gattaper/backup")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "create" -> choose(Intent.ACTION_CREATE_DOCUMENT, result)
                        "pick" -> choose(Intent.ACTION_OPEN_DOCUMENT, result)
                        "read" -> {
                            val uri = Uri.parse(call.argument<String>("uri"))
                            result.success(contentResolver.openInputStream(uri)!!
                                .bufferedReader().use { it.readText() })
                        }
                        "write" -> {
                            val uri = Uri.parse(call.argument<String>("uri"))
                            contentResolver.openOutputStream(uri, "wt")!!
                                .bufferedWriter().use { it.write(call.argument<String>("text")!!) }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("backup", e.message, null)
                }
            }
    }

    private fun choose(action: String, result: MethodChannel.Result) {
        if (waiting != null) return result.error("busy", "Pemilih file masih terbuka", null)
        val intent = Intent(action).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = if (action == Intent.ACTION_CREATE_DOCUMENT) "application/json" else "*/*"
            putExtra(Intent.EXTRA_TITLE, "gattaper_backup.json")
        }
        startActivityForResult(intent, code)
        waiting = result
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != code) return super.onActivityResult(requestCode, resultCode, data)
        val result = waiting ?: return
        waiting = null
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri != null) {
            try {
                // simpan izin biar besok-besok masih bisa nulis
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (e: Exception) {
                return result.error("izin", e.message, null)
            }
        }
        result.success(uri?.toString())
    }
}
