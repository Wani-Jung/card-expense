package com.wani.card_expense

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.zip.Deflater
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * 부가기능 > 사진 줄여 보내기 (2.2.12). 예전 개인 앱(v2.0.0)의 줄이는 방식을 그대로 옮겼다:
 * - 긴 변 1280px, JPEG 품질 60 한 가지 (그 앱이 smart diet 등급표 M 을 쓴 값). 목표 용량 반복 압축 없음
 * - 결과는 JPEG 로 새로 만들어서 EXIF(위치·촬영기기 등)가 전부 빠진다. 촬영 일시는 파일 이름에만 쓴다
 * - 사진마다 따로 처리해 한 장이 실패해도 나머지는 계속(4장씩). 변환이 안 되면(HEIC 를 못 여는 기기 등)
 *   원본을 우리 폴더로 '복사'해 원래 확장자 그대로 담는다 — 사용자 원본 경로는 절대 쥐지 않는다(지울 때 원본이 지워질 수 있어서)
 * 그 앱은 flutter_image_compress 의 minWidth 를 역산했지만 여기선 디코더에 바로 목표 크기를 준다.
 * 회전은 ImageDecoder(안드로이드 9~)가 EXIF 방향을 적용해서 읽고, 그 아래는 EXIF 방향대로 돌린다.
 */
object PhotoShrink {
    const val LONG_SIDE = 1280
    const val QUALITY = 60
    const val DIR = "photos"

    private val stamp = SimpleDateFormat("yyyyMMddHHmmss", Locale.US)
    private val exifDate = SimpleDateFormat("yyyy:MM:dd HH:mm:ss", Locale.US)

    fun dir(context: Context) = File(context.cacheDir, DIR).apply { mkdirs() }

    /** 하루 넘은 파일은 지운다 (메일 앱이 아직 읽고 있을 수 있어서 방금 만든 건 안 지움) */
    fun cleanOld(context: Context) {
        val limit = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
        dir(context).listFiles()?.forEach { if (it.lastModified() < limit) it.delete() }
    }

    /** 여러 장을 4장씩 동시에. 결과 순서는 고른 순서 그대로, 실패는 error 칸 */
    fun shrinkAll(context: Context, uris: List<Uri>): List<Map<String, Any?>> {
        val pool = Executors.newFixedThreadPool(4)
        try {
            val used = HashSet<String>()
            val jobs: List<Future<Map<String, Any?>>> = uris.map { uri ->
                pool.submit<Map<String, Any?>> {
                    try {
                        shrinkOne(context, uri, used)
                    } catch (e: Throwable) {
                        mapOf("uri" to uri.toString(), "error" to (e.message ?: e.javaClass.simpleName), "name" to displayName(context, uri))
                    }
                }
            }
            return jobs.map { it.get() }
        } finally {
            pool.shutdown()
        }
    }

    private fun shrinkOne(context: Context, uri: Uri, used: MutableSet<String>): Map<String, Any?> {
        val cr = context.contentResolver
        val origSize = sizeOf(context, uri)
        val taken = takenAt(context, uri)
        val base = synchronized(used) { uniqueBase(stamp.format(taken), used) }
        val out = File(dir(context), "scaled_$base.jpg")
        val ok = try {
            val bmp = decodeScaled(context, uri) ?: throw IllegalStateException("decode")
            out.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, QUALITY, it) }
            bmp.recycle()
            out.length() > 0
        } catch (_: Throwable) {
            out.delete()
            false
        }
        if (ok) {
            return mapOf(
                "uri" to uri.toString(), "path" to out.absolutePath, "name" to out.name,
                "base" to base, "origSize" to origSize, "size" to out.length(), "fallback" to false,
            )
        }
        // 변환 실패 → 원본을 복사해 원래 확장자 그대로 (사진을 버리지 않는다)
        val ext = extensionOf(context, uri)
        val raw = File(dir(context), "raw_$base.$ext")
        cr.openInputStream(uri)?.use { input -> raw.outputStream().use { input.copyTo(it) } }
            ?: throw IllegalStateException("open")
        return mapOf(
            "uri" to uri.toString(), "path" to raw.absolutePath, "name" to raw.name,
            "base" to base, "origSize" to raw.length(), "size" to raw.length(), "fallback" to true,
        )
    }

    /** 사용자가 '원본으로' 바꾼 사진: 원본을 우리 폴더로 복사 (이름 original_촬영일시.확장자) */
    /** 사진 여러 장을 ZIP 하나로 (예전 앱처럼 압축 없이 묶기만 — JPEG 는 더 안 줄어든다). 같은 이름은 _1 */
    fun zip(context: Context, paths: List<String>, name: String): String {
        val out = File(dir(context), name)
        val used = HashSet<String>()
        ZipOutputStream(out.outputStream().buffered()).use { z ->
            z.setLevel(Deflater.NO_COMPRESSION)
            for (p in paths) {
                val f = File(p)
                var n = f.name
                var i = 1
                while (!used.add(n)) n = f.nameWithoutExtension + "_" + (i++) + "." + f.extension
                z.putNextEntry(ZipEntry(n))
                f.inputStream().use { it.copyTo(z) }
                z.closeEntry()
            }
        }
        return out.absolutePath
    }

    fun copyOriginal(context: Context, uri: Uri, base: String): String {
        val ext = extensionOf(context, uri)
        val f = File(dir(context), "original_$base.$ext")
        if (!f.exists() || f.length() == 0L) {
            context.contentResolver.openInputStream(uri)?.use { input -> f.outputStream().use { input.copyTo(it) } }
                ?: throw IllegalStateException("open")
        }
        return f.absolutePath
    }

    private fun uniqueBase(s: String, used: MutableSet<String>): String {
        var b = s
        var n = 1
        while (!used.add(b)) b = "${s}_${n++}"
        return b
    }

    private fun decodeScaled(context: Context, uri: Uri): Bitmap? {
        if (Build.VERSION.SDK_INT >= 28) {
            val src = ImageDecoder.createSource(context.contentResolver, uri)
            return ImageDecoder.decodeBitmap(src) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val w = info.size.width
                val h = info.size.height
                val long = maxOf(w, h)
                if (long > LONG_SIDE) {
                    val s = LONG_SIDE.toDouble() / long
                    decoder.setTargetSize(maxOf(1, (w * s).toInt()), maxOf(1, (h * s).toInt()))
                }
            }
        }
        // 안드로이드 8 이하: 2의 거듭제곱으로 먼저 줄여 읽고, 정확히 맞추고, EXIF 방향대로 돌린다
        val cr = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        cr.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        val long = maxOf(bounds.outWidth, bounds.outHeight)
        if (long <= 0) return null
        var sample = 1
        while (long / (sample * 2) >= LONG_SIDE) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        var bmp = cr.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) } ?: return null
        val cur = maxOf(bmp.width, bmp.height)
        val m = Matrix()
        if (cur > LONG_SIDE) m.postScale(LONG_SIDE.toFloat() / cur, LONG_SIDE.toFloat() / cur)
        when (orientation(context, uri)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
        }
        if (!m.isIdentity) {
            val r = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
            if (r != bmp) bmp.recycle()
            bmp = r
        }
        return bmp
    }

    private fun orientation(context: Context, uri: Uri): Int = try {
        context.contentResolver.openInputStream(uri)?.use {
            ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } ?: ExifInterface.ORIENTATION_NORMAL
    } catch (_: Throwable) {
        ExifInterface.ORIENTATION_NORMAL
    }

    /** 촬영 일시(EXIF) → 없으면 파일 수정 시각 → 없으면 지금 */
    private fun takenAt(context: Context, uri: Uri): Date {
        try {
            context.contentResolver.openInputStream(uri)?.use {
                val ex = ExifInterface(it)
                val s = ex.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL) ?: ex.getAttribute(ExifInterface.TAG_DATETIME)
                if (s != null) exifDate.parse(s)?.let { d -> return d }
            }
        } catch (_: Throwable) {
        }
        try {
            context.contentResolver.query(uri, arrayOf("last_modified", "date_modified"), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val i = c.getColumnIndex("last_modified")
                    if (i >= 0 && !c.isNull(i)) return Date(c.getLong(i))
                    val j = c.getColumnIndex("date_modified")
                    if (j >= 0 && !c.isNull(j)) return Date(c.getLong(j) * 1000)
                }
            }
        } catch (_: Throwable) {
        }
        return Date()
    }

    private fun sizeOf(context: Context, uri: Uri): Long {
        try {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
                if (c.moveToFirst() && !c.isNull(0)) return c.getLong(0)
            }
        } catch (_: Throwable) {
        }
        return try {
            context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: 0L
        } catch (_: Throwable) {
            0L
        }
    }

    private fun displayName(context: Context, uri: Uri): String? = try {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        }
    } catch (_: Throwable) {
        null
    }

    private fun extensionOf(context: Context, uri: Uri): String {
        displayName(context, uri)?.substringAfterLast('.', "")?.lowercase()?.takeIf { it.isNotEmpty() && it.length <= 5 }
            ?.let { return it }
        val mime = context.contentResolver.getType(uri)
        return mime?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) } ?: "jpg"
    }
}
