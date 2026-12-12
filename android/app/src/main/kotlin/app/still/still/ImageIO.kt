package app.still.still

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ColorSpace
import android.graphics.Matrix
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import androidx.exifinterface.media.ExifInterface
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.util.UUID
import kotlin.math.max

object ImageIO {
    fun orientationMatrix(o: Int): Matrix? {
        val m = Matrix()
        when (o) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { m.postRotate(90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> { m.postRotate(-90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(-90f)
            else -> return null
        }
        return m
    }

    fun mapIo(e: Exception): CamError {
        val msg = e.message ?: e.toString()
        return if (e is CamError) e
        else if (msg.contains("ENOSPC") || msg.contains("No space left")) CamError("storage_full", msg)
        else CamError("io_error", msg)
    }

    fun decodeUpright(ctx: Context, path: String, maxDimension: Int?): Map<String, Any?> {
        val f = File(path)
        if (!f.exists()) throw CamError("io_error", "File not found: $path")
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw CamError("io_error", "Cannot decode $path")

        var sample = 1
        if (maxDimension != null && maxDimension > 0) {
            // Largest power of two that still leaves the long edge >= maxDimension.
            while (max(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxDimension) sample *= 2
        }
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
            inPremultiplied = false
            inPreferredColorSpace = ColorSpace.get(ColorSpace.Named.SRGB)
        }
        var bmp = BitmapFactory.decodeFile(path, opts) ?: throw CamError("io_error", "Decode failed: $path")

        val orientation = try {
            ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (e: Exception) { ExifInterface.ORIENTATION_NORMAL }
        val m = orientationMatrix(orientation)
        if (m != null) {
            val r = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
            if (r !== bmp) bmp.recycle()
            bmp = r
        }
        if (maxDimension != null && maxDimension > 0 && max(bmp.width, bmp.height) > maxDimension) {
            val s = maxDimension.toFloat() / max(bmp.width, bmp.height)
            val r = Bitmap.createScaledBitmap(bmp, max(1, Math.round(bmp.width * s)), max(1, Math.round(bmp.height * s)), true)
            if (r !== bmp) bmp.recycle()
            bmp = r
        }
        val w = bmp.width
        val h = bmp.height
        val out = File(ctx.cacheDir, "still_raw_${UUID.randomUUID()}.rgba")
        try {
            RandomAccessFile(out, "rw").use { raf ->
                val ch = raf.channel
                if (bmp.rowBytes == w * 4) {
                    val buf = ByteBuffer.allocateDirect(bmp.byteCount)
                    bmp.copyPixelsToBuffer(buf)
                    buf.position(0)
                    while (buf.hasRemaining()) ch.write(buf)
                } else {
                    val row = IntArray(w)
                    val bb = ByteBuffer.allocateDirect(w * 4)
                    for (y in 0 until h) {
                        bmp.getPixels(row, 0, w, 0, y, w, 1)
                        bb.clear()
                        for (p in row) {
                            bb.put(((p shr 16) and 0xFF).toByte()); bb.put(((p shr 8) and 0xFF).toByte())
                            bb.put((p and 0xFF).toByte()); bb.put(((p ushr 24) and 0xFF).toByte())
                        }
                        bb.flip()
                        while (bb.hasRemaining()) ch.write(bb)
                    }
                }
            }
        } catch (e: IOException) {
            out.delete()
            throw mapIo(e)
        } finally {
            bmp.recycle()
        }
        return mapOf("rawPath" to out.absolutePath, "width" to w, "height" to h)
    }

    private val EXIF_SKIP = listOf(
        "THUMBNAIL", "ORF", "RW2", "STRIP", "JPEG_INTERCHANGE", "DNG", "DEFAULT_CROP", "SUB_IFD", "PHOTOMETRIC",
        "BITS_PER", "COMPRESSION", "SAMPLES_PER", "PLANAR", "NEW_SUBFILE", "SUBFILE", "MAKER_NOTE", "IFD_POINTER",
        "ROWS_PER", "IMAGE_WIDTH", "IMAGE_LENGTH", "PIXEL_", "ORIENTATION", "SOFTWARE", "XMP", "COLOR_SPACE",
    )

    private val exifTags: List<String> by lazy {
        ExifInterface::class.java.fields
            .filter { it.name.startsWith("TAG_") && it.type == String::class.java }
            .filter { f -> EXIF_SKIP.none { f.name.contains(it) } }
            .mapNotNull { runCatching { it.get(null) as String }.getOrNull() }
    }

    fun encodeImage(
        rawPath: String, width: Int, height: Int, format: String, quality: Double,
        exifSourcePath: String?, outPath: String, software: String,
    ): Map<String, Any?> {
        if (format != "jpeg") throw CamError("unsupported", "Format $format is not supported on Android")
        val raw = File(rawPath)
        if (!raw.exists() || raw.length() < width.toLong() * height * 4) throw CamError("invalid_args", "Raw file missing or too small")
        val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            RandomAccessFile(raw, "r").use { raf ->
                val buf = ByteBuffer.allocateDirect(width * height * 4)
                val ch = raf.channel
                while (buf.hasRemaining()) if (ch.read(buf) < 0) break
                buf.position(0)
                bmp.copyPixelsFromBuffer(buf)
            }
            bmp.setHasAlpha(false)
            File(outPath).parentFile?.mkdirs()
            BufferedOutputStream(FileOutputStream(outPath)).use {
                if (!bmp.compress(Bitmap.CompressFormat.JPEG, (quality.coerceIn(0.0, 1.0) * 100).toInt(), it)) {
                    throw CamError("io_error", "JPEG compression failed")
                }
            }
        } catch (e: Exception) {
            throw mapIo(e)
        } finally {
            bmp.recycle()
        }
        try {
            val dst = ExifInterface(outPath)
            if (exifSourcePath != null && File(exifSourcePath).exists()) {
                val src = ExifInterface(exifSourcePath)
                for (tag in exifTags) src.getAttribute(tag)?.let { dst.setAttribute(tag, it) }
            }
            dst.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
            dst.setAttribute(ExifInterface.TAG_IMAGE_WIDTH, width.toString())
            dst.setAttribute(ExifInterface.TAG_IMAGE_LENGTH, height.toString())
            dst.setAttribute(ExifInterface.TAG_PIXEL_X_DIMENSION, width.toString())
            dst.setAttribute(ExifInterface.TAG_PIXEL_Y_DIMENSION, height.toString())
            dst.setAttribute(ExifInterface.TAG_SOFTWARE, software)
            dst.setAttribute(ExifInterface.TAG_COLOR_SPACE, "1") // sRGB
            dst.saveAttributes()
        } catch (e: Exception) {
            throw mapIo(e)
        }
        return mapOf("path" to outPath)
    }

    private fun insert(ctx: Context, path: String, mime: String, album: String): Uri {
        val src = File(path)
        if (!src.exists()) throw CamError("io_error", "File not found: $path")
        val resolver = ctx.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, src.name)
            put(MediaStore.Images.Media.MIME_TYPE, mime)
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/$album")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw CamError("io_error", "MediaStore insert failed")
        try {
            resolver.openOutputStream(uri)?.use { os -> src.inputStream().use { it.copyTo(os, 1 shl 16) } }
                ?: throw CamError("io_error", "Cannot open MediaStore output")
            val done = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw mapIo(e)
        }
        return uri
    }

    fun saveToLibrary(ctx: Context, path: String, mime: String, rawDngPath: String?, album: String): Map<String, Any?> {
        val uri = insert(ctx, path, mime, album)
        val res = mutableMapOf<String, Any?>("ok" to true, "id" to uri.toString())
        if (rawDngPath != null) {
            try {
                insert(ctx, rawDngPath, "image/x-adobe-dng", album)
                res["rawSaved"] = true
            } catch (e: Exception) {
                res["rawSaved"] = false
                res["rawError"] = e.message
            }
        }
        return res
    }

    fun saveVideoToLibrary(ctx: Context, path: String, album: String): Map<String, Any?> {
        val src = File(path)
        if (!src.exists()) throw CamError("io_error", "Video file not found: $path")
        val resolver = ctx.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, src.name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/$album")
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw CamError("io_error", "MediaStore video insert failed")
        try {
            resolver.openOutputStream(uri)?.use { os -> src.inputStream().use { it.copyTo(os, 1 shl 16) } }
                ?: throw CamError("io_error", "Cannot open MediaStore video output")
            val done = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw mapIo(e)
        }
        return mapOf("ok" to true, "id" to uri.toString())
    }
}
