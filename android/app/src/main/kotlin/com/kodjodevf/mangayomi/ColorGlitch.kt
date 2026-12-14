package com.kodjodevf.mangayomi

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.app.ActivityManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Colours a black-and-white page with one of the downloaded models.
 *
 * Each model sees a small copy of the page and predicts its colours; the ink of
 * the full page is then laid over them, so line art and text stay sharp.
 */
object ColorGlitch {
    private const val TAG = "GlitchColor"

    // What "run" answers with.
    private const val DONE = 0
    private const val IN_COLOR = 1
    private const val TOO_LARGE = 2
    private const val FAILED = -1
    private const val CANCELLED = -2
    private const val NO_MEMORY = -3

    private const val MAX_PIXELS = 16_000_000L
    private const val MAX_WORK_PIXELS = 1_500_000.0
    private const val MAX_ASPECT = 3.0
    private const val NEEDED_MEMORY = 600L shl 20
    private const val IDLE_MS = 30_000L

    private class Plane(val width: Int, val height: Int, val values: FloatArray)

    /** Colours in 0..1, one plane per channel; only [width] x [height] is page. */
    private class Colors(
        val width: Int,
        val height: Int,
        val stride: Int,
        val plane: Int,
        val values: FloatArray,
        val scale: Float,
        val offset: Float,
    )

    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val lock = Any()
    private val jobs = HashSet<Int>()
    private var running: Pair<Int, OrtSession.RunOptions>? = null
    private var session: OrtSession? = null
    private var sessionPath: String? = null
    private var runtimeLoaded = false
    private val release = Runnable { executor.execute { close() } }

    fun attach(context: Context, engine: FlutterEngine) {
        val app = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, "glitch/image_color").setMethodCallHandler { call, result ->
            when (call.method) {
                "supported" -> result.success(Process.is64Bit() && android.os.Build.SUPPORTED_64_BIT_ABIS.contains("arm64-v8a"))
                "cancel" -> {
                    val id = call.argument<Int>("id")
                    synchronized(lock) {
                        jobs.remove(id)
                        running?.let { (current, options) -> if (current == id) options.setTerminate(true) }
                    }
                    result.success(null)
                }
                "run" -> {
                    val id = call.argument<Int>("id")
                    val kind = call.argument<String>("kind")
                    val model = call.argument<String>("model")
                    val source = call.argument<String>("source")
                    val target = call.argument<String>("target")
                    val runtime = call.argument<String>("runtime")
                    if (id == null || kind == null || model == null || source == null || target == null) {
                        result.success(FAILED)
                        return@setMethodCallHandler
                    }
                    synchronized(lock) { jobs.add(id) }
                    main.removeCallbacks(release)
                    executor.execute {
                        var problem: Throwable? = null
                        val status = try {
                            run(app, id, kind, model, source, target, runtime)
                        } catch (e: OutOfMemoryError) {
                            close()
                            NO_MEMORY
                        } catch (e: Throwable) {
                            if (active(id)) Log.w(TAG, "run $kind", e)
                            problem = e
                            FAILED
                        }
                        val answer = if (active(id)) status else CANCELLED
                        if (answer != DONE) File(target).delete()
                        synchronized(lock) { jobs.remove(id) }
                        main.post {
                            main.removeCallbacks(release)
                            main.postDelayed(release, IDLE_MS)
                            val reason = problem
                            if (answer == FAILED && reason != null) result.error("color", reason.toString(), null)
                            else result.success(answer)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun active(id: Int) = synchronized(lock) { jobs.contains(id) }

    private fun close() {
        session?.close()
        session = null
        sessionPath = null
    }

    private fun open(context: Context, model: String, runtime: String?): OrtSession? {
        session?.let { if (sessionPath == model) return it }
        close()
        val memory = ActivityManager.MemoryInfo()
        (context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(memory)
        if (memory.lowMemory || memory.availMem - memory.threshold < NEEDED_MEMORY) return null
        if (!runtimeLoaded) {
            // The downloaded NPU or GPU bundle has its own build of the engine,
            // and the first one loaded serves the whole app.
            val bundled = runtime?.let { File(it, "libonnxruntime.so") }
            if (bundled?.isFile == true) System.load(bundled.path)
            runtimeLoaded = true
        }
        Process.setThreadPriority(Process.THREAD_PRIORITY_DEFAULT + 4 * Process.THREAD_PRIORITY_LESS_FAVORABLE)
        val started = System.nanoTime()
        return OrtSession.SessionOptions().use { options ->
            options.setIntraOpNumThreads(min(4, Runtime.getRuntime().availableProcessors()))
            // Reused buffers double the peak memory for a page at a time.
            options.setCPUArenaAllocator(false)
            options.setMemoryPatternOptimization(false)
            options.addConfigEntry("session.intra_op.allow_spinning", "0")
            OrtEnvironment.getEnvironment().createSession(model, options)
        }.also {
            session = it
            sessionPath = model
            Log.i(TAG, "opened ${File(model).parentFile?.name} ${(System.nanoTime() - started) / 1_000_000} ms")
        }
    }

    private fun run(context: Context, id: Int, kind: String, model: String, source: String, target: String, runtime: String?): Int {
        if (!active(id)) return CANCELLED
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(source, bounds)
        val width = bounds.outWidth
        val height = bounds.outHeight
        if (width <= 0 || height <= 0) return FAILED
        // A long strip would be shrunk to nothing.
        if (width.toLong() * height > MAX_PIXELS || max(width, height).toDouble() / min(width, height) > MAX_ASPECT) return TOO_LARGE
        val bitmap = BitmapFactory.decodeFile(source, BitmapFactory.Options().apply {
            inPreferredConfig = Bitmap.Config.ARGB_8888
            inMutable = true
        }) ?: return FAILED
        try {
            if (inColor(bitmap)) return IN_COLOR
            val started = System.nanoTime()
            val ink = ink(bitmap)
            if (!active(id)) return CANCELLED
            val session = open(context, model, runtime) ?: return NO_MEMORY
            val (colors, low) = predict(id, session, kind, ink, width, height) ?: return CANCELLED
            if (!active(id)) return CANCELLED
            val predicted = System.nanoTime()
            paint(bitmap, ink, low, colors)
            FileOutputStream(target).use { if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 94, it)) return FAILED }
            Log.i(TAG, "$kind ${width}x$height model=${(predicted - started) / 1_000_000} ms paint=${(System.nanoTime() - predicted) / 1_000_000} ms")
            return DONE
        } finally {
            bitmap.recycle()
        }
    }

    /** Whether the page has colours of its own; one tint all over is not that. */
    private fun inColor(bitmap: Bitmap): Boolean {
        val small = Bitmap.createScaledBitmap(bitmap, min(96, bitmap.width), min(96, bitmap.height), true)
        val pixels = IntArray(small.width * small.height)
        small.getPixels(pixels, 0, small.width, 0, 0, small.width, small.height)
        if (small !== bitmap) small.recycle()
        var red = 0L
        var blue = 0L
        for (p in pixels) {
            val green = p shr 8 and 255
            red += (p shr 16 and 255) - green
            blue += (p and 255) - green
        }
        val tintRed = red.toInt() / pixels.size
        val tintBlue = blue.toInt() / pixels.size
        val colored = pixels.count { p ->
            val green = p shr 8 and 255
            abs((p shr 16 and 255) - green - tintRed) + abs((p and 255) - green - tintBlue) > 36
        }
        return colored * 100 > pixels.size * 3
    }

    private fun ink(bitmap: Bitmap): ByteArray {
        val width = bitmap.width
        val ink = ByteArray(width * bitmap.height)
        val row = IntArray(width)
        for (y in 0 until bitmap.height) {
            bitmap.getPixels(row, 0, width, 0, y, width, 1)
            val start = y * width
            for (x in 0 until width) {
                val p = row[x]
                ink[start + x] = ((299 * (p shr 16 and 255) + 587 * (p shr 8 and 255) + 114 * (p and 255) + 500) / 1000).toByte()
            }
        }
        return ink
    }

    /** Averages [ink] over the area of each target pixel, in 0..1. */
    private fun shrink(ink: ByteArray, width: Int, height: Int, toWidth: Int, toHeight: Int): Plane {
        val out = FloatArray(toWidth * toHeight)
        val row = FloatArray(toWidth)
        val perColumn = toWidth.toDouble() / width
        val perRow = toHeight.toDouble() / height
        for (y in 0 until height) {
            row.fill(0f)
            val start = y * width
            for (x in 0 until width) {
                val value = (ink[start + x].toInt() and 255) / 255f
                val from = x * perColumn
                val to = min(toWidth.toDouble(), from + perColumn)
                var cell = from.toInt()
                while (cell < to) {
                    row[cell] += value * (min(to, cell + 1.0) - max(from, cell.toDouble())).toFloat()
                    cell++
                }
            }
            val from = y * perRow
            val to = min(toHeight.toDouble(), from + perRow)
            var cell = from.toInt()
            while (cell < to) {
                val weight = (min(to, cell + 1.0) - max(from, cell.toDouble())).toFloat()
                val target = cell * toWidth
                for (x in 0 until toWidth) out[target + x] += row[x] * weight
                cell++
            }
        }
        return Plane(toWidth, toHeight, out)
    }

    /** [plane] on a white sheet of [width] x [height]. */
    private fun padded(plane: Plane, width: Int, height: Int): FloatArray {
        val out = FloatArray(width * height)
        out.fill(1f)
        for (y in 0 until plane.height) plane.values.copyInto(out, y * width, y * plane.width, (y + 1) * plane.width)
        return out
    }

    private fun multiple(value: Int) = (value + 31) / 32 * 32

    private fun predict(id: Int, session: OrtSession, kind: String, ink: ByteArray, width: Int, height: Int): Pair<Colors, Plane>? {
        fun fitted(longSide: Int): Plane {
            val scale = longSide.toDouble() / max(width, height)
            return shrink(ink, width, height, max(1, (width * scale).roundToInt()), max(1, (height * scale).roundToInt()))
        }
        val env = OrtEnvironment.getEnvironment()
        fun tensor(values: FloatArray, vararg shape: Long) = OnnxTensor.createTensor(env, FloatBuffer.wrap(values), shape)
        val feed = HashMap<String, OnnxTensor>()
        val low: Plane
        val outWidth: Int
        val outHeight: Int
        val sheetWidth: Int
        val signed: Boolean
        try {
            when (kind) {
                "int8" -> {
                    low = fitted(576)
                    val w = multiple(low.width)
                    val h = multiple(low.height)
                    // Ink, then colour hints and their mask, which stay empty.
                    feed["sketch_and_hints"] = tensor(padded(low, w, h).copyOf(5 * w * h), 1, 5, h.toLong(), w.toLong())
                    outWidth = low.width
                    outHeight = low.height
                    sheetWidth = w
                    signed = true
                }
                "v6" -> {
                    // Trained on pages squeezed to this square. The optional
                    // guide inputs are zeros, as its author runs it.
                    val side = 512
                    low = shrink(ink, width, height, side, side)
                    feed["L_bw"] = tensor(FloatArray(side * side) { low.values[it] * 2 - 1 }, 1, 1, side.toLong(), side.toLong())
                    feed["sam_level0"] = tensor(FloatArray(256 * 32 * 32), 1, 256, 32, 32)
                    feed["sam_level1"] = tensor(FloatArray(256 * 16 * 16), 1, 256, 16, 16)
                    feed["wd14_embedding"] = tensor(FloatArray(1024), 1, 1024)
                    outWidth = side
                    outHeight = side
                    sheetWidth = side
                    signed = true
                }
                "unet" -> {
                    val small = fitted(768)
                    val w = multiple(small.width)
                    val h = multiple(small.height)
                    val scale = min(1.0, sqrt(MAX_WORK_PIXELS / (width.toDouble() * height)))
                    low = shrink(ink, width, height, (width * scale).roundToInt(), (height * scale).roundToInt())
                    val grayWidth = max(low.width, (low.width.toDouble() * w / small.width).roundToInt())
                    val grayHeight = max(low.height, (low.height.toDouble() * h / small.height).roundToInt())
                    feed["gray"] = tensor(padded(low, grayWidth, grayHeight), 1, 1, grayHeight.toLong(), grayWidth.toLong())
                    feed["small"] = tensor(padded(small, w, h), 1, 1, h.toLong(), w.toLong())
                    outWidth = low.width
                    outHeight = low.height
                    sheetWidth = grayWidth
                    signed = false
                }
                else -> throw IllegalArgumentException(kind)
            }
            OrtSession.RunOptions().use { options ->
                synchronized(lock) {
                    if (!jobs.contains(id)) return null
                    running = id to options
                }
                try {
                    session.run(feed, options).use { result ->
                        val values = result[0] as OnnxTensor
                        val buffer = values.floatBuffer
                        val copy = FloatArray(buffer.remaining())
                        buffer.get(copy)
                        return Colors(
                            outWidth, outHeight, sheetWidth, copy.size / 3, copy,
                            if (signed) .5f else 1f, if (signed) .5f else 0f,
                        ) to low
                    }
                } finally {
                    synchronized(lock) { running = null }
                }
            }
        } finally {
            feed.values.forEach { it.close() }
        }
    }

    /** Where each of [size] pixels falls between two of [from]. */
    private class Steps(size: Int, from: Int) {
        val first = IntArray(size)
        val second = IntArray(size)
        val share = FloatArray(size)

        init {
            for (i in 0 until size) {
                val at = ((i + .5) * from / size - .5).coerceIn(0.0, from - 1.0)
                first[i] = at.toInt()
                second[i] = min(from - 1, first[i] + 1)
                share[i] = (at - first[i]).toFloat()
            }
        }
    }

    /**
     * Writes the colours into [bitmap], enlarged to it and shaded by how much
     * darker or lighter the page's ink is than what the model saw there.
     */
    private fun paint(bitmap: Bitmap, ink: ByteArray, low: Plane, colors: Colors) {
        val width = bitmap.width
        val height = bitmap.height
        val colorX = Steps(width, colors.width)
        val colorY = Steps(height, colors.height)
        val lowX = Steps(width, low.width)
        val lowY = Steps(height, low.height)
        val row = IntArray(width)
        for (y in 0 until height) {
            val top = colorY.first[y] * colors.stride
            val bottom = colorY.second[y] * colors.stride
            val down = colorY.share[y]
            val lowTop = lowY.first[y] * low.width
            val lowBottom = lowY.second[y] * low.width
            val lowDown = lowY.share[y]
            for (x in 0 until width) {
                val lx0 = lowX.first[x]
                val lx1 = lowX.second[x]
                val lowRight = lowX.share[x]
                val seen = mix(
                    mix(low.values[lowTop + lx0], low.values[lowTop + lx1], lowRight),
                    mix(low.values[lowBottom + lx0], low.values[lowBottom + lx1], lowRight),
                    lowDown,
                )
                val shade = min(2f, ((ink[y * width + x].toInt() and 255) / 255f + .02f) / (seen + .02f)) * 255f
                val x0 = colorX.first[x]
                val x1 = colorX.second[x]
                val right = colorX.share[x]
                var pixel = 255
                for (channel in 0 until 3) {
                    val start = channel * colors.plane
                    val value = mix(
                        mix(colors.values[start + top + x0], colors.values[start + top + x1], right),
                        mix(colors.values[start + bottom + x0], colors.values[start + bottom + x1], right),
                        down,
                    ) * colors.scale + colors.offset
                    pixel = pixel shl 8 or (value * shade + .5f).toInt().coerceIn(0, 255)
                }
                row[x] = pixel
            }
            bitmap.setPixels(row, 0, width, 0, y, width, 1)
        }
    }

    private fun mix(a: Float, b: Float, share: Float) = a + (b - a) * share
}
