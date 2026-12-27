package ly.p2p.usdt_lyd_tracker

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.util.Log
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

object ReceiptOcrHelper {
    const val CHANNEL_NAME = "ly.p2p.usdt_lyd_tracker/receipt_ocr"
    private const val TAG = "ReceiptOCR"

    fun scanImage(
        context: Context,
        imagePath: String,
        onSuccess: (Map<String, Any?>) -> Unit,
        onError: (String) -> Unit
    ) {
        try {
            val file = File(imagePath)
            if (!file.exists()) {
                Log.e(TAG, "Image file not found: $imagePath")
                onError("Image file not found: $imagePath")
                return
            }

            val fileModifiedMs = file.lastModified()
            Log.i(TAG, "Scanning image: $imagePath (${file.length()} bytes)")

            val orientedBitmap = decodeScaledOrientedBitmap(file, maxSide = 1920)
            val inputImage: InputImage
            val imgWidth: Int
            val imgHeight: Int

            if (orientedBitmap != null) {
                inputImage = InputImage.fromBitmap(orientedBitmap, 0)
                imgWidth = max(1, orientedBitmap.width)
                imgHeight = max(1, orientedBitmap.height)
                Log.i(TAG, "Using InputImage.fromBitmap ${imgWidth}x${imgHeight}")
            } else {
                inputImage = InputImage.fromFilePath(context, Uri.fromFile(file))
                val dims = readOrientedDimensions(file)
                imgWidth = max(1, dims.first)
                imgHeight = max(1, dims.second)
                Log.i(TAG, "Fallback InputImage.fromFilePath ${imgWidth}x${imgHeight}")
            }

            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            recognizer.process(inputImage)
                .addOnSuccessListener { visionText ->
                    try {
                        val linesList = mutableListOf<Map<String, Any>>()
                        for (block in visionText.textBlocks) {
                            for (line in block.lines) {
                                val box = line.boundingBox ?: continue
                                val left = (box.left.toDouble() / imgWidth).coerceIn(0.0, 1.0)
                                val top = (box.top.toDouble() / imgHeight).coerceIn(0.0, 1.0)
                                val right = (box.right.toDouble() / imgWidth).coerceIn(0.0, 1.0)
                                val bottom = (box.bottom.toDouble() / imgHeight).coerceIn(0.0, 1.0)
                                val colorHint = orientedBitmap?.let {
                                    sampleRowBandColor(it, left, top, right, bottom)
                                } ?: "neutral"

                                linesList.add(
                                    mapOf(
                                        "text" to line.text,
                                        "left" to left,
                                        "top" to top,
                                        "right" to right,
                                        "bottom" to bottom,
                                        "colorHint" to colorHint
                                    )
                                )
                            }
                        }

                        Log.i(TAG, "OCR succeeded: ${linesList.size} lines")
                        for ((i, l) in linesList.withIndex()) {
                            val topStr = "%.3f".format(l["top"] as Double)
                            val leftStr = "%.3f".format(l["left"] as Double)
                            Log.i(TAG, "  [$i] t=$topStr l=$leftStr c=${l["colorHint"]} | ${l["text"]}")
                        }

                        onSuccess(
                            mapOf(
                                "width" to imgWidth,
                                "height" to imgHeight,
                                "fileModifiedMs" to fileModifiedMs,
                                "fullText" to visionText.text,
                                "lines" to linesList
                            )
                        )
                    } catch (t: Throwable) {
                        Log.e(TAG, "Failed to process OCR result", t)
                        onError("OCR process error: ${t.javaClass.simpleName}: ${t.message}")
                    } finally {
                        orientedBitmap?.recycle()
                        recognizer.close()
                    }
                }
                .addOnFailureListener { e ->
                    Log.e(TAG, "ML Kit OCR failure", e)
                    orientedBitmap?.recycle()
                    recognizer.close()
                    onError("OCR failed: ${e.javaClass.simpleName}: ${e.message}")
                }
        } catch (t: Throwable) {
            Log.e(TAG, "scanImage crashed", t)
            onError("OCR crash: ${t.javaClass.simpleName}: ${t.message}")
        }
    }

    private fun readExifOrientation(file: File): Int {
        return try {
            val exif = ExifInterface(file.absolutePath)
            exif.getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    private fun readOrientedDimensions(file: File): Pair<Int, Int> {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, opts)
        val rawW = max(1, opts.outWidth)
        val rawH = max(1, opts.outHeight)
        return when (readExifOrientation(file)) {
            ExifInterface.ORIENTATION_ROTATE_90,
            ExifInterface.ORIENTATION_ROTATE_270,
            ExifInterface.ORIENTATION_TRANSPOSE,
            ExifInterface.ORIENTATION_TRANSVERSE -> Pair(rawH, rawW)
            else -> Pair(rawW, rawH)
        }
    }

    private fun decodeScaledOrientedBitmap(file: File, maxSide: Int): Bitmap? {
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.absolutePath, bounds)
            val largest = max(bounds.outWidth, bounds.outHeight)
            var sampleSize = 1
            while (largest / sampleSize > maxSide * 2) {
                sampleSize *= 2
            }
            val decodeOpts = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            val raw = BitmapFactory.decodeFile(file.absolutePath, decodeOpts) ?: return null
            val orientation = readExifOrientation(file)
            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.preScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.preScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.preScale(-1f, 1f)
                }
                else -> return raw
            }
            val rotated = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
            if (rotated != raw) {
                raw.recycle()
            }
            rotated
        } catch (t: Throwable) {
            Log.e(TAG, "decodeScaledOrientedBitmap failed", t)
            null
        }
    }

    private fun sampleRowBandColor(
        bitmap: Bitmap,
        leftNorm: Double,
        topNorm: Double,
        rightNorm: Double,
        bottomNorm: Double
    ): String {
        val w = bitmap.width
        val h = bitmap.height
        if (w <= 0 || h <= 0) return "neutral"

        val xStart = ((leftNorm - 0.18).coerceAtLeast(0.0) * w).toInt().coerceIn(0, w - 1)
        val xEnd = ((rightNorm + 0.18).coerceAtMost(1.0) * w).toInt().coerceIn(xStart, w - 1)
        val yStart = (topNorm * h).toInt().coerceIn(0, h - 1)
        val yEnd = (bottomNorm * h).toInt().coerceIn(yStart, h - 1)
        var greenCount = 0
        var redCount = 0

        val yStep = max(1, (yEnd - yStart) / 14)
        var y = yStart
        while (y <= yEnd) {
            var x = xStart
            while (x <= xEnd) {
                val px = bitmap.getPixel(x, y)
                val r = Color.red(px)
                val g = Color.green(px)
                val b = Color.blue(px)
                if (g > 120 && (g - r) > 35 && (g - b) > 10) {
                    greenCount++
                } else if (r > 150 && g < 115 && (r - g) > 65 && (r - b) > 20) {
                    redCount++
                }
                x += 4
            }
            y += yStep
        }

        return when {
            greenCount >= 10 && greenCount > redCount * 1.5 -> "green"
            redCount >= 10 && redCount > greenCount * 1.5 -> "red"
            else -> "neutral"
        }
    }

    fun copySharedUrisToCache(context: Context, intent: Intent?): List<String> {
        if (intent == null) return emptyList()
        Log.i(TAG, "Incoming intent action=${intent.action} type=${intent.type}")
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_SEND -> {
                if (intent.type?.startsWith("image/") == true) {
                    val uri = extractSingleUri(intent)
                    if (uri != null) uris.add(uri)
                }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                if (intent.type?.startsWith("image/") == true) {
                    uris.addAll(extractMultipleUris(intent))
                }
            }
            else -> return emptyList()
        }

        if (uris.isEmpty()) {
            val clip = intent.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i)?.uri?.let { uris.add(it) }
                }
                Log.i(TAG, "Extracted ${uris.size} URI(s) from intent.clipData fallback")
            }
        }

        if (uris.isEmpty()) {
            Log.w(TAG, "No URIs found in share intent")
            return emptyList()
        }
        val dir = File(context.cacheDir, "shared_receipts")
        if (!dir.exists()) {
            dir.mkdirs()
        }

        val copiedPaths = mutableListOf<String>()
        val ts = System.currentTimeMillis()
        for ((idx, uri) in uris.withIndex()) {
            try {
                val outFile = File(dir, "receipt_${ts}_$idx.jpg")
                context.contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(outFile).use { output ->
                        input.copyTo(output)
                    }
                }
                if (outFile.exists() && outFile.length() > 0) {
                    Log.i(TAG, "Copied shared URI -> ${outFile.absolutePath} (${outFile.length()} bytes)")
                    copiedPaths.add(outFile.absolutePath)
                } else {
                    Log.e(TAG, "Copied shared file is empty for uri=$uri")
                }
            } catch (t: Throwable) {
                Log.e(TAG, "Failed to copy shared URI=$uri", t)
            }
        }
        return copiedPaths
    }

    @Suppress("DEPRECATION")
    private fun extractSingleUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    }

    @Suppress("DEPRECATION")
    private fun extractMultipleUris(intent: Intent): List<Uri> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java) ?: emptyList()
        } else {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList()
        }
    }
}
