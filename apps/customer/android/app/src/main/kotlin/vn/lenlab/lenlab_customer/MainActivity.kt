package vn.lenlab.lenlab_customer

import io.flutter.embedding.android.FlutterActivity
import android.app.Activity
import android.content.Intent
import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore.Images.Media
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var qrResult: MethodChannel.Result? = null
    private var qrBytes: ByteArray? = null
    private val qrRequest = 7412

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vn.lenlab/payments")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveQr") { result.notImplemented(); return@setMethodCallHandler }
                if (qrResult != null) { result.error("busy", "Đang lưu ảnh QR.", null); return@setMethodCallHandler }
                val bytes = call.argument<ByteArray>("bytes")
                val mime = call.argument<String>("mime")
                if (bytes == null || bytes.isEmpty() || bytes.size > 5 * 1024 * 1024 ||
                    mime !in listOf("image/png", "image/jpeg")) {
                    result.error("invalid_image", "Ảnh QR không hợp lệ.", null); return@setMethodCallHandler
                }
                val filename = call.argument<String>("filename")?.replace(Regex("[^A-Za-z0-9_.-]"), "") ?: "LENLAB-QR.png"
                qrResult = result
                if (Build.VERSION.SDK_INT >= 29) {
                    Thread {
                        val saved = runCatching {
                            val values = ContentValues().apply {
                                put(Media.DISPLAY_NAME, filename)
                                put(Media.MIME_TYPE, mime)
                                put(Media.RELATIVE_PATH, "Pictures/LENLAB")
                                put(Media.IS_PENDING, 1)
                            }
                            val uri = checkNotNull(contentResolver.insert(Media.EXTERNAL_CONTENT_URI, values))
                            try {
                                checkNotNull(contentResolver.openOutputStream(uri)).use { it.write(bytes) }
                                values.clear()
                                values.put(Media.IS_PENDING, 0)
                                check(contentResolver.update(uri, values, null, null) == 1)
                            } catch (error: Exception) {
                                contentResolver.delete(uri, null, null)
                                throw error
                            }
                        }
                        runOnUiThread {
                            qrResult = null
                            if (saved.isSuccess) result.success(true)
                            else result.error("save_failed", "Không lưu được ảnh QR vào thư viện.", null)
                        }
                    }.start()
                    return@setMethodCallHandler
                }
                qrBytes = bytes
                try {
                    startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = mime
                        putExtra(Intent.EXTRA_TITLE, filename)
                    }, qrRequest)
                } catch (_: Exception) {
                    qrResult = null; qrBytes = null
                    result.error("save_failed", "Không mở được nơi lưu ảnh.", null)
                }
            }
    }

    @Deprecated("Used by the system document picker")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != qrRequest) return
        val result = qrResult ?: return
        val bytes = qrBytes
        qrResult = null; qrBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) { result.success(false); return }
        Thread {
            try {
                val stream = contentResolver.openOutputStream(uri) ?: error("No output stream")
                stream.use { it.write(bytes) }
                runOnUiThread { result.success(true) }
            } catch (_: Exception) {
                runOnUiThread { result.error("save_failed", "Không lưu được ảnh QR.", null) }
            }
        }.start()
    }
}
