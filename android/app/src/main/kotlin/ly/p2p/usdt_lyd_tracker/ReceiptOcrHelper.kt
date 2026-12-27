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
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

object ReceiptOcrHelper {
    const val CHANNEL_NAME = "ly.p2p.usdt_lyd_tracker/receipt_ocr"

    fun scanImage(
        context: Context,
        imagePath: String,
        onSuccess: (Map<String, Any?>) -> Unit,
        onError: (String) -> Unit
    ) {
        val file = File(imagePath)
        if (!file.exists()) {
            onError("Image file not found: $imagePath")
            return
        }

        val fileModifiedMs = file.lastModified()
        val inputImage: InputImage
        try {
            inputImage = InputImage.fromFilePath(context, Uri.fromFile(file))
        } catch (e: Exception) {
            onError("Failed to load image: ${e.message}")
            return
        }

        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        recognizer.process(inputImage)
            .addOnSuccessListener { visionText ->
                var bitmap: Bitmap? = null
                try {
                    val orientedDims = readOrientedDimensions(file)
                    val imgWidth = max(1, orientedDims.first)
                    val imgHeight = max(1, orientedDims.second)

                    bitmap = decodeScaledOrientedBitmap(file, maxSide = 1280)
                    val linesList = mutableListOf<Map<String, Any>>()

                    for (block in visionText.textBlocks) {
                        for (line in block.lines) {
                            val box = line.boundingBox ?: continue
                            val left = (box.left.toDouble() / imgWidth).coerceIn(0.0, 1.0)
                            val top = (box.top.toDouble() / imgHeight).coerceIn(0.0, 1.0)
                            val right = (box.right.toDouble() / imgWidth).coerceIn(0.0, 1.0)
                            val bottom = (box.bottom.toDouble() / imgHeight).coerceIn(0.0, 1.0)
                            val colorHint = bitmap?.let { sampleRowBandColor(it, top, bottom) } ?: "neutral"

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

                    onSuccess(
                        mapOf(
                            "width" to imgWidth,
                            "height" to imgHeight,
                            "fileModifiedMs" to fileModifiedMs,
                            "fullText" to visionText.text,
                            "lines" to linesList
                        )
                    )
                } catch (e: Exception) {
                    onError("Failed to process OCR result: ${e.message}")
                } finally {
                    bitmap?.recycle()
                    recognizer.close()
                }
            }
            .addOnFailureListener { e ->
                recognizer.close()
                onError("OCR failed: ${e.message}")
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
        } catch (_: Exception) {
            null
        }
    }

    private fun sampleRowBandColor(bitmap: Bitmap, topNorm: Double, bottomNorm: Double): String {
        val w = bitmap.width
        val h = bitmap.height
        if (w <= 0 || h <= 0) return "neutral"

        val yStart = (topNorm * h).toInt().coerceIn(0, h - 1)
        val yEnd = (bottomNorm * h).toInt().coerceIn(yStart, h - 1)
        var greenCount = 0
        var redCount = 0

        val yStep = max(1, (yEnd - yStart) / 14)
        var y = yStart
        while (y <= yEnd) {
            var x = 0
            while (x < w) {
                val px = bitmap.getPixel(x, y)
                val r = Color.red(px)
                val g = Color.green(px)
                val b = Color.blue(px)
                if (g > 110 && (g - r) > 30 && (g - b) > 10) {
                    greenCount++
                } else if (r > 125 && (r - g) > 35 && (r - b) > 25) {
                    redCount++
                }
                x += 4
            }
            y += yStep
        }

        return when {
            greenCount >= 18 && greenCount > redCount * 1.5 -> "green"
            redCount >= 18 && redCount > greenCount * 1.5 -> "red"
            else -> "neutral"
        }
    }

    fun copySharedUrisToCache(context: Context, intent: Intent?): List<String> {
        if (intent == null) return emptyList()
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

        if (uris.isEmpty()) return emptyList()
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
                    copiedPaths.add(outFile.absolutePath)
                }
            } catch (_: Exception) {
                // Skip unreadable URI gracefully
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
