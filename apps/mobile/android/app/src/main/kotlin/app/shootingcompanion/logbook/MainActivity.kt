package app.shootingcompanion.logbook

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.StatFs
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.zip.CRC32
import java.util.zip.ZipFile
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var document: Pair<MethodChannel.Result, File>? = null
    private var capture: Pair<MethodChannel.Result, String>? = null

    private fun captured(batch: String): List<String> {
        require(UUID.fromString(batch).toString() == batch)
        val folder = File(filesDir, "logbook-camera/$batch")
        return folder.listFiles().orEmpty().filter {
            it.isFile && it.name.matches(Regex("[0-9]+[.]jpg")) && it.length() > 0
        }.sortedBy { it.name }.map { it.absolutePath }
    }

    private fun local(path: String): File {
        val file = File(path).canonicalFile
        require(file.path.startsWith(filesDir.canonicalPath + File.separator) ||
            file.path.startsWith(cacheDir.canonicalPath + File.separator))
        return file
    }

    private fun offThread(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                val error = if (e.message?.contains("ENOSPC") == true) "NO_SPACE" else "FILE"
                runOnUiThread { result.error(error, "Controleer het bestand en de vrije ruimte.", e.javaClass.simpleName) }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "app.shootingcompanion.logbook/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "readCapture", "capture" -> {
                    val batch = call.argument<String>("batch")!!
                    if (call.method == "readCapture") {
                        result.success(captured(batch))
                    } else if (capture != null) {
                        result.error("BUSY","De camera is nog open.",null)
                    } else {
                        capture = result to batch
                        try {
                            startActivityForResult(Intent(this, DocumentCamera::class.java)
                                .putExtra("batch", batch)
                                .putExtra("single", call.argument<Boolean>("single") == true), 7816)
                        } catch (_: Exception) {
                            capture = null
                            result.error("CAMERA","De camera kon niet openen.",null)
                        }
                    }
                }
                "free" -> result.success(StatFs(filesDir.path).availableBytes)
                "unpackPhotos" -> offThread(result) {
                    val zip = local(call.argument<String>("path")!!)
                    val folder = local(call.argument<String>("folder")!!)
                    require(folder.isDirectory && folder.name.endsWith(".album"))
                    readAlbum(zip,folder)
                }
                "prepare" -> offThread(result) {
                    val source = local(call.argument<String>("source")!!)
                    val thumb = local(call.argument<String>("thumb")!!)
                    val normalized = call.argument<String>("normalized")?.let(::local)
                    val turns = call.argument<Int>("turns") ?: 0
                    val probe = call.argument<Boolean>("probe") == true
                    require(turns in 0..3)
                    val tags = runCatching { ExifInterface(source) }.getOrNull()
                    var w = 0
                    var h = 0
                    // ImageDecoder applies EXIF rotation and mirroring. The original
                    // always stays intact. Only the working copy is downsampled.
                    val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(source)) { decoder, info, _ ->
                        w = info.size.width
                        h = info.size.height
                        require(w > 0 && h > 0)
                        val limit = if (normalized == null) 360 else if (probe) 1600 else 4096
                        val ratio = minOf(1.0, limit.toDouble() / max(w, h))
                        decoder.setTargetSize(max(1, (w * ratio).roundToInt()), max(1, (h * ratio).roundToInt()))
                        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    }
                    try {
                        normalized?.outputStream()?.use { stream ->
                            val oriented = if (turns == 0) bitmap else Bitmap.createBitmap(
                                bitmap,0,0,bitmap.width,bitmap.height,Matrix().apply { setRotate(90f*turns) },false)
                            try {
                                check(oriented.compress(Bitmap.CompressFormat.JPEG, 97, stream))
                            } finally { if (oriented !== bitmap) oriented.recycle() }
                        }
                        val small = if (normalized == null) bitmap else {
                            val scale = minOf(1.0, 360.0 / max(bitmap.width, bitmap.height))
                            Bitmap.createScaledBitmap(bitmap, max(1,(bitmap.width*scale).roundToInt()),
                                max(1,(bitmap.height*scale).roundToInt()), true)
                        }
                        try {
                            thumb.outputStream().use { check(small.compress(Bitmap.CompressFormat.JPEG, 84, it)) }
                        } finally { if (small !== bitmap) small.recycle() }
                    } finally { bitmap.recycle() }
                    mapOf("w" to w, "h" to h,
                        "orientation" to (tags?.getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) ?: 1),
                        "date" to tags?.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL))
                }
                "open", "save" -> {
                    if (document != null) {
                        result.error("BUSY","Er staat nog een bestand open.",null)
                        return@setMethodCallHandler
                    }
                    try {
                        val save = call.method == "save"
                        val file = local(call.argument<String>("path")!!)
                        val request = Intent(if (save) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                        request.addCategory(Intent.CATEGORY_OPENABLE)
                        request.type = if (save) call.argument<String>("mime")!! else "*/*"
                        if (save) request.putExtra(Intent.EXTRA_TITLE,call.argument<String>("name"))
                        document = result to file
                        startActivityForResult(request, if (save) 7814 else 7815)
                    } catch (_: Exception) {
                        document = null
                        result.error("PICK","Kan de bestandskiezer niet openen.",null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    // Archive names are display data only. Files receive generated names
    // inside one app-owned folder. Enforce limits on expanded bytes too.
    private fun readAlbum(zip: File, folder: File): Map<String, Any> {
        val result = mutableListOf<Map<String,String>>()
        var skipped = 0
        val reserve = 32L * 1024 * 1024
        val maxTotal = 2L * 1024 * 1024 * 1024
        val maxFile = 64L * 1024 * 1024
        var total = 0L
        val buffer = ByteArray(128*1024)
        ZipFile(zip).use { archive ->
            require(archive.size() <= 3000)
            for (entry in archive.entries()) {
                if (entry.isDirectory) continue
                val name = entry.name.substringAfterLast('/').substringAfterLast('\\')
                if (name.startsWith(".") || name.substringAfterLast('.', "").lowercase()
                    !in setOf("jpg","jpeg","png","webp","heic","heif") || entry.size !in 1..maxFile) {
                    skipped++
                    continue
                }
                require(result.size < 500 && total + entry.size <= maxTotal)
                if (entry.size > StatFs(folder.path).availableBytes - reserve) throw IOException("ENOSPC")
                val file = File(folder, UUID.randomUUID().toString()+".part")
                val crc = CRC32()
                var written = 0L
                try {
                    archive.getInputStream(entry).use { input ->
                        file.outputStream().use { out ->
                            while (true) {
                                val n = input.read(buffer)
                                if (n == -1) break
                                written += n
                                total += n
                                if (total > maxTotal || written > entry.size || written > maxFile)
                                    throw IOException("ZIP limit")
                                crc.update(buffer,0,n)
                                out.write(buffer,0,n)
                            }
                        }
                    }
                    if (crc.value != entry.crc || written != entry.size) throw IOException("CRC")
                    result.add(mapOf("file" to file.name, "name" to name.take(255)))
                } catch (e: IOException) {
                    file.delete()
                    if (e.message?.contains("ENOSPC")==true || total>maxTotal) throw e
                    skipped++
                }
            }
        }
        return mapOf("images" to result, "skipped" to skipped)
    }

    @Deprecated("FlutterActivity dispatches plugin activities here")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 7816) {
            val (reply, batch) = capture ?: return
            capture = null
            reply.success(captured(batch))
            return
        }
        if (requestCode != 7814 && requestCode != 7815) {
            super.onActivityResult(requestCode,resultCode,data)
            return
        }
        val (reply, file) = document ?: return
        document = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            reply.success(false)
            return
        }
        offThread(reply) {
            if (requestCode == 7814) {
                requireNotNull(contentResolver.openOutputStream(uri,"wt")).use { out ->
                    file.inputStream().use { check(it.copyTo(out, 256 * 1024) == file.length()) }
                }
            } else {
                val size = contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null,null,null)?.use {
                    if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null
                }
                if (size != null && size > StatFs(filesDir.path).availableBytes - 16L*1024*1024)
                    throw java.io.IOException("ENOSPC")
                requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                    file.outputStream().use { out -> input.copyTo(out,256*1024) }
                }
            }
            true
        }
    }
    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
