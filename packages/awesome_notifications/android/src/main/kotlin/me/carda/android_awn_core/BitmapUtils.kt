package me.carda.android_awn_core

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.Shader
import io.flutter.FlutterInjector
import java.io.BufferedInputStream
import java.io.File
import java.net.URL

/**
 * Loads a [Bitmap] from a media reference, supporting the four awesome
 * notifications media sources by scheme prefix:
 * `https://` (network), `asset://` (Flutter asset), `file://` (local file) and
 * `resource://type/name` (Android resource). Mirrors the original AndroidAwnCore
 * BitmapUtils.
 *
 * NOTE: network/file/asset decoding does I/O; call off the main thread.
 */
class BitmapUtils private constructor() {
    companion object {
        private var instance: BitmapUtils? = null
        fun getInstance(): BitmapUtils = instance ?: BitmapUtils().also { instance = it }
    }

    /** A circle cut from the center of [source] (the avatar look of a person). */
    fun circleCrop(source: Bitmap): Bitmap {
        val size = minOf(source.width, source.height)
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        }
        Canvas(output).drawCircle(size / 2f, size / 2f, size / 2f, paint)
        return output
    }

    /**
     * 0.12 `roundBitmap`, quirk included: same size as [bitmap], cut by a
     * circle centered on it whose radius is half its WIDTH (a portrait image
     * keeps flat top/bottom edges; a landscape one is cropped above/below).
     */
    fun roundBitmap(bitmap: Bitmap): Bitmap {
        val output = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint()
        val rect = Rect(0, 0, bitmap.width, bitmap.height)
        paint.isAntiAlias = true
        canvas.drawARGB(0, 0, 0, 0)
        paint.color = 0xff424242.toInt()
        var bitmapWidth = bitmap.width.toFloat()
        var bitmapHeight = bitmap.height.toFloat()
        if (bitmapWidth <= 0 || bitmapHeight <= 0) return bitmap
        bitmapWidth /= 2
        bitmapHeight /= 2
        canvas.drawCircle(bitmapWidth, bitmapHeight, bitmapWidth, paint)
        paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
        canvas.drawBitmap(bitmap, rect, rect, paint)
        return output
    }

    /** 0.12 `getBitmapFromSource(context, path, roundedBitmap)`. */
    fun getBitmapFromSource(context: Context, path: String?, rounded: Boolean): Bitmap? {
        val bitmap = getBitmapFromSource(context, path) ?: return null
        return if (rounded) roundBitmap(bitmap) else bitmap
    }

    private enum class MediaSource { NETWORK, FILE, ASSET, RESOURCE, UNKNOWN }

    fun getBitmapFromSource(context: Context, path: String?): Bitmap? {
        if (path.isNullOrEmpty()) return null
        return when (mediaSource(path)) {
            MediaSource.NETWORK -> bitmapFromUrl(clean(path))
            MediaSource.FILE -> bitmapFromFile(clean(path))
            MediaSource.ASSET -> bitmapFromAsset(context, clean(path))
            MediaSource.RESOURCE -> bitmapFromResource(context, clean(path))
            MediaSource.UNKNOWN -> null
        }
    }

    private fun mediaSource(path: String): MediaSource {
        val lower = path.lowercase()
        return when {
            lower.startsWith(MediaSourcePrefix.NETWORK_HTTP) ||
                lower.startsWith(MediaSourcePrefix.NETWORK_HTTPS) -> MediaSource.NETWORK
            lower.startsWith(MediaSourcePrefix.FILE) -> MediaSource.FILE
            lower.startsWith(MediaSourcePrefix.RESOURCE) -> MediaSource.RESOURCE
            lower.startsWith(MediaSourcePrefix.ASSET) -> MediaSource.ASSET
            else -> MediaSource.UNKNOWN
        }
    }

    /** Strips the scheme prefix (network URLs are kept whole). */
    private fun clean(path: String): String {
        val lower = path.lowercase()
        return when {
            lower.startsWith(MediaSourcePrefix.HTTP) -> path
            lower.startsWith(MediaSourcePrefix.ASSET) ->
                path.substring(MediaSourcePrefix.ASSET.length)
            lower.startsWith(MediaSourcePrefix.FILE) ->
                path.substring(MediaSourcePrefix.FILE.length)
            lower.startsWith(MediaSourcePrefix.RESOURCE) ->
                path.substring(MediaSourcePrefix.RESOURCE.length)
            else -> path
        }
    }

    private fun bitmapFromUrl(url: String): Bitmap? = try {
        val connection = URL(url).openConnection().apply {
            connectTimeout = 5000
            readTimeout = 5000
            connect()
        }
        BufferedInputStream(connection.getInputStream(), 8192).use {
            BitmapFactory.decodeStream(it)
        }
    } catch (e: Exception) {
        e.printStackTrace()
        null
    }

    private fun bitmapFromFile(path: String): Bitmap? = try {
        BitmapFactory.decodeFile(File(path).absolutePath)
    } catch (e: Exception) {
        e.printStackTrace()
        null
    }

    private fun bitmapFromAsset(context: Context, path: String): Bitmap? = try {
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(path)
        context.assets.open(key).use { BitmapFactory.decodeStream(it) }
    } catch (e: Exception) {
        e.printStackTrace()
        null
    }

    /**
     * 0.12 `getDrawableResourceId`: the id of `resource://type/name` (the
     * prefix is optional), trying `res_name` first (the name 0.12 documents to
     * keep a resource from being shrunk), then `name`. 0 when missing.
     */
    fun getDrawableResourceId(context: Context, reference: String?): Int {
        if (reference.isNullOrEmpty()) return 0
        val parts = clean(reference).split("/")
        if (parts.size < 2) return 0
        val (type, label) = parts[0] to parts[1]
        return try {
            context.resources.getIdentifier("res_$label", type, context.packageName)
                .takeIf { it != 0 }
                ?: context.resources.getIdentifier(label, type, context.packageName)
        } catch (_: Exception) {
            0
        }
    }

    /** `resource://type/name`, e.g. `resource://drawable/app_icon`. */
    /** 0.12.1 `BitmapResourceDecoder`: a resource image as PNG, null when there's none. */
    fun getResourcePng(context: Context, reference: String): ByteArray? {
        val bitmap = bitmapFromResource(context, reference) ?: return null
        return java.io.ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    }

    private fun bitmapFromResource(context: Context, reference: String): Bitmap? {
        val parts = reference.split("/")
        if (parts.size < 2) return null
        val resourceId = context.resources.getIdentifier(
            parts[1], parts[0], context.packageName
        )
        if (resourceId == 0) return null
        return try {
            BitmapFactory.decodeResource(context.resources, resourceId)
        } catch (e: Exception) {
            e.printStackTrace()
            null
        }
    }
}
