package br.com.por_agora

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val requestZip = 4831
    private var pending: MethodChannel.Result? = null
    private val archive get() = File(cacheDir, "por-agora.zip")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        archive.delete()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "br.com.por_agora/export")
            .setMethodCallHandler { call, reply ->
                when (call.method) {
                    "prepare" -> reply.success(archive.absolutePath)
                    "save" -> {
                        if (pending != null || !archive.isFile) {
                            reply.error("unavailable", null, null)
                        } else {
                            pending = reply
                            try {
                                startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "application/zip"
                                    putExtra(Intent.EXTRA_TITLE, archive.name)
                                }, requestZip)
                            } catch (_: Exception) {
                                pending = null
                                reply.error("picker", null, null)
                            }
                        }
                    }
                    else -> reply.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != requestZip) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val reply = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            reply.success(false)
            return
        }
        Thread {
            try {
                require(uri.scheme == "content")
                requireNotNull(contentResolver.openOutputStream(uri)).use { output ->
                    archive.inputStream().use { it.copyTo(output) }
                }
                runOnUiThread { reply.success(true) }
            } catch (_: Exception) {
                runOnUiThread { reply.error("write", null, null) }
            } finally {
                archive.delete()
            }
        }.start()
    }
}
