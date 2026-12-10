package com.yg.recipe_book

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File
import java.nio.FloatBuffer
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** 一行识别结果，坐标是原图像素。 */
class OcrLine(
    val text: String,
    val left: Float,
    val top: Float,
    val right: Float,
    val bottom: Float,
    val score: Float,
    /** 出自第几片（从 0 数），排查分片边界问题时用得上。 */
    val tile: Int = -1,
    /**
     * 短框跑了两次识别时，落选那次的「文本=分数」。
     * 真机的 ONNX Runtime 和电脑上的数值不完全一致，只有看到这个才能判断
     * 加白边到底帮没帮上忙。
     */
    val alt: String? = null,
)

/**
 * 本地 OCR：PaddleOCR PP-OCRv4（det + rec）跑在 ONNX Runtime 上。
 *
 * 与原来的 ML Kit 实现相比，中文菜谱截图上的错字大幅减少：ML Kit 会把
 * 「肘子骨头」认成「时子骨头」、「干辣椒」认成「千辣椒」，菜名整行丢失；
 * PP-OCRv4 同一张图基本全对。
 *
 * 整图由本类自己分片（1400px 高、80px 重叠），不经过 Flutter 解码，
 * 所以没有 8192px 的降采样限制。
 */
class OcrEngine(
    private val context: Context,
    /** 分片识别进度回调：(已完成片数, 总片数)。 */
    private val onProgress: ((Int, Int) -> Unit)? = null,
) {

    private val env: OrtEnvironment = OrtEnvironment.getEnvironment()
    private var det: OrtSession? = null
    private var rec: OrtSession? = null
    private var chars: List<String> = emptyList()
    private val lock = Any()

    /// 检测阶段丢弃的框及原因，随结果一起返回，便于定位漏字。
    private val detDropped = ArrayList<OcrLine>()

    /// 当前分片在整图中的纵向偏移。检测阶段的框是分片内坐标，
    /// 记录被丢弃的框时要加上它才对得上整图。
    private var tileTopOffset = 0

    private val tileHeight = 1400
    // 分片重叠。80 时行高 41px 的正文只要落在接缝附近就会贴边：
    // 真机上「至肉发白。」这一行距 tile 顶部只有 30px、距上一片底部 8px，
    // 检测网络在边缘丢细节，行尾的「白。」两片都没认出来。
    // 240 保证每行至少有一片是离边界 100px 以上的。
    private val tileOverlap = 240
    // 检测时的短边目标。736 时 1080 宽的截图要缩到 0.68 倍，
    // 行尾一两个字和很短的用量行容易整个漏掉。960 只缩 0.89 倍，
    // 行尾的「白。」这种才检得出来。
    private val detLimit = 960
    private val detThresh = 0.25f
    private val boxThresh = 0.4f
    private val unclipRatio = 1.6f
    private val recHeight = 48
    // PP-OCRv4 训练时最宽 320（约 6.7 个字宽），但长行硬压到 320 会把字挤糊，
    // 行尾几个字尤其容易认错或直接丢掉。菜谱一行 20 来个字，按比例约 1100 宽，
    // 这里放宽到 1280，只在上限处兜底。
    private val maxRecWidth = 1280

    /** 宽度小于这个值的框（约 6 个字以内）会做两次识别取高分。 */
    private val shortBoxWidth = 250
    private val padPx = 2

    /// 第二次识别要多赢这么多倍（按整句似然）才换结果。
    private val multiPickGain = 1.4f

    private fun ensureLoaded() {
        if (det != null && rec != null && chars.isNotEmpty()) return
        synchronized(lock) {
            if (det != null && rec != null && chars.isNotEmpty()) return
            val dir = File(context.filesDir, "ocr_models")
            if (!dir.exists()) dir.mkdirs()

            fun model(name: String, asset: String): String {
                val f = File(dir, name)
                // 模型文件较大，只在缺失或大小不符时重新解包。
                val need = !f.exists() || f.length() == 0L
                if (need) {
                    context.assets.open("ocr/$asset").use { input ->
                        f.outputStream().use { out -> input.copyTo(out, 64 * 1024) }
                    }
                }
                return f.absolutePath
            }

            val opts = OrtSession.SessionOptions()
            opts.setIntraOpNumThreads(max(2, Runtime.getRuntime().availableProcessors() / 2))
            opts.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)

            det = env.createSession(model("det.onnx", "det.onnx"), opts)
            rec = env.createSession(model("rec.onnx", "rec.onnx"), opts)

            val keysFile = File(dir, "keys.txt")
            if (!keysFile.exists() || keysFile.length() == 0L) {
                context.assets.open("ocr/keys.txt").use { input ->
                    keysFile.outputStream().use { out -> input.copyTo(out) }
                }
            }
            chars = keysFile.readLines(Charsets.UTF_8).filter { it.isNotEmpty() }
        }
    }

    /** 识别结果，附带图片原始尺寸（Flutter 侧解码会把长边压到 8192，坐标必须按原图算）。 */
    class OcrResult(
    val lines: List<OcrLine>,
    val width: Int,
    val height: Int,
    /** 检测到了但被置信度过滤掉的行，排查时用来区分「没发现」和「认不准」。 */
    val dropped: List<OcrLine> = emptyList(),
)

    /** 识别一张本地图片，返回按阅读顺序排好的行。 */
    fun recognize(path: String): OcrResult {
        ensureLoaded()
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return OcrResult(emptyList(), 0, 0)

        // 控制总像素，避免超长截图把内存打爆。
        val maxPixels = 32_000_000L
        var sample = 1
        while ((bounds.outWidth.toLong() / sample) * (bounds.outHeight.toLong() / sample) > maxPixels) {
            sample *= 2
        }
        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val full = BitmapFactory.decodeFile(path, decodeOpts)
            ?: return OcrResult(emptyList(), bounds.outWidth, bounds.outHeight)
        val scaleBack = sample.toFloat()

        // 整张长截图最坏几十 MB。中途抛异常（模型/内存问题）时必须主动回收，
        // 光等 GC 在低内存设备上很容易直接 OOM。
        try {
            // 先按高度算出总片数，识别过程中报百分比。
            val totalTiles = if (full.height <= tileHeight) {
              1
            } else {
              ((full.height - tileOverlap) / (tileHeight - tileOverlap)) + 1
            }
            var tileDone = 0
            onProgress?.invoke(0, totalTiles)

            val all = ArrayList<OcrLine>()
            val dropped = ArrayList<OcrLine>()
            detDropped.clear()
            var top = 0
            while (top < full.height) {
                val h = min(tileHeight, full.height - top)
                if (h < 12) break
                val tile = Bitmap.createBitmap(full, 0, top, full.width, h)
                val detBitmap = tile.copy(Bitmap.Config.ARGB_8888, false)
                tileTopOffset = top
                try {
                    val boxes = detect(detBitmap)
                    for (b in boxes) {
                        val cropped = cropQuad(full, b.points, top)
                        if (cropped == null) {
                            val ys0 = b.points.map { it[1] + top }
                            val xs0 = b.points.map { it[0] }
                            dropped.add(
                                OcrLine(
                                    text = "cropFail",
                                    left = xs0.min() * scaleBack,
                                    top = ys0.min() * scaleBack,
                                    right = xs0.max() * scaleBack,
                                    bottom = ys0.max() * scaleBack,
                                    score = b.score,
                                    tile = tileDone,
                                )
                            )
                            continue
                        }
                        val (text, score, altNote) = recognizeLine(cropped)
                        cropped.recycle()
                        if (text.isBlank() || score < 0.4f) {
                            // 连识别结果为空串的框也记下来：能区分「检测没发现」
                            // 和「检测到了但认不出来」。
                            if (dropped.size < 300) {
                                val ys2 = b.points.map { it[1] + top }
                                val xs2 = b.points.map { it[0] }
                                dropped.add(
                                    OcrLine(
                                        text = if (text.isBlank()) "recEmpty" else text,
                                        left = xs2.min() * scaleBack,
                                        top = ys2.min() * scaleBack,
                                        right = xs2.max() * scaleBack,
                                        bottom = ys2.max() * scaleBack,
                                        score = score,
                                        tile = tileDone,
                                    )
                                )
                            }
                            continue
                        }
                        val ys = b.points.map { it[1] + top }
                        val xs = b.points.map { it[0] }
                        all.add(
                            OcrLine(
                                text = text,
                                left = xs.min() * scaleBack,
                                top = ys.min() * scaleBack,
                                right = xs.max() * scaleBack,
                                bottom = ys.max() * scaleBack,
                                score = score,
                                tile = tileDone,
                                alt = altNote,
                            )
                        )

                        // 行首补检（1.9.117）。
                        //
                        // det 对「行首孤零零一个序号」几乎不响应：A5 回锅肉那张
                        // `2、` `4、` `7、` 三处，概率整块压在阈值以下，
                        // `dropped` 里连一条记录都没有，不是被阈值挡掉的。
                        // 于是框的左边界正好落在序号右边，序号连图都没进裁剪，
                        // rec 认不出来，解析层就少了 3 步（内容并进上一步）。
                        //
                        // 这里只看框左边那一小段（≤1.2 行高，够一两个字），
                        // 单独裁出来认一次，认得准就当独立一行交给 Dart 按 y 合并。
                        // 绝不动正文框的裁剪范围——rec 的输入宽高比一变整行结果就跟着抖。
                        val lx = xs.min()
                        val ly = ys.min()
                        val ly1 = ys.max()
                        val lh = (ly1 - ly).toDouble()
                        if (lx > 100 && lh > 8) {
                            val mark = inkMark(full, lx.toInt(), ly.toInt(), ly1.toInt(), lh)
                            if (mark != null) {
                                // 只裁墨迹那一段加两像素白边，不连它到框边的空白一起裁：
                                // 空白里常混着装饰线、项目符号，认出来就是 `-2.` 这种
                                val bx = (mark[0] - 2).coerceAtLeast(0)
                                val by = ly.toInt().coerceAtLeast(0)
                                val bw = (mark[1] + 3 - bx).coerceAtLeast(4)
                                val bh = lh.toInt().coerceAtLeast(4)
                                if (bx + bw <= full.width && by + bh <= full.height) {
                                    val strip = Bitmap.createBitmap(full, bx, by, bw, bh)
                                    val st: String
                                    val ss: Float
                                    try {
                                        val r = recognizeLine(strip)
                                        st = r.first
                                        ss = r.second
                                    } finally {
                                        if (!strip.isRecycled) strip.recycle()
                                    }
                                    val clean = cleanStepMark(st)
                                    val prev = all[all.size - 1]
                                    val body = prev.text.trimStart(
                                        '、', '，', ',', '。', '.', '·', '-', ':', '：', ' ', '\u3000'
                                    )
                                    // 只给长正文行补行首序号。
                                    // 用料名、数量、菜名都短，左边那一列是相邻文字（`500克`、
                                    // 勾选框），补进来就成了 `芥兰 2、`、`牛腩肉 5、` 这种脏条目。
                                    // 已经以数字开头的行，说明序号本来就在框里（A4 海报认成
                                    // `4炒番茄`），再补一遍会变成 `4、4炒番茄`。
                                    val ok = clean != null && ss >= 0.5f &&
                                        body.length >= 12 && !body[0].isDigit()
                                    if (ok) {
                                        // 前置拼到本行，不新增行：正文框的裁剪范围没动过，
                                        // 多出一行反而会在 y 排序里和它抢位置。
                                        // 这一步是整条修改能成立的关键 —— 一旦让 rec 重见
                                        // 更宽的输入，`4、` 会带回前导逗号，B4 低清图丢用料。
                                        val prev = all[all.size - 1]
                                        all[all.size - 1] = OcrLine(
                                            text = clean + prev.text.trimStart(
                                                '、', '，', ',', '。', '.', '·', '-', ':', '：', ' ', '\u3000'
                                            ),
                                            left = bx * scaleBack,
                                            top = prev.top,
                                            right = prev.right,
                                            bottom = prev.bottom,
                                            score = prev.score,
                                            tile = prev.tile,
                                        )
                                    }
                                }
                            }
                        }
                    }
                } finally {
                    // 单张图里任何一步抛异常，位图也要还回去，不能漏一片
                    if (!tile.isRecycled) tile.recycle()
                    if (!detBitmap.isRecycled) detBitmap.recycle()
                }
                tileDone++
                onProgress?.invoke(min(tileDone, totalTiles), totalTiles)
                if (top + h >= full.height) break
                top += tileHeight - tileOverlap
            }
            // 上报解码前声明的原始尺寸，而不是可能被 inSampleSize 缩小的实际位图。
            // 检测阶段丢的框在记录时已经加过分片偏移，这里原样带出即可。
            for (d in detDropped) dropped.add(d)
            return OcrResult(dedupe(all), bounds.outWidth, bounds.outHeight, dropped)
        } finally {
            if (!full.isRecycled) full.recycle()
            tileTopOffset = 0
        }
    }

    // ---------- 检测 ----------

    private class Box(val points: List<FloatArray>, val score: Float)

    private fun detect(src: Bitmap): List<Box> {
        val session = det ?: return emptyList()
        // 短边放大到 detLimit，长边不超过 2000，且两边都是 32 的倍数。
        val w0 = src.width.toFloat()
        val h0 = src.height.toFloat()
        var scale = 1f
        val minSide = min(w0, h0)
        if (minSide < detLimit) scale = detLimit / minSide
        var w = (w0 * scale).toInt()
        var h = (h0 * scale).toInt()
        val maxSide = max(w, h)
        if (maxSide > 2000) {
            val k = 2000f / maxSide
            w = (w * k).toInt()
            h = (h * k).toInt()
            scale *= k
        }
        w = max(32, (w + 31) / 32 * 32)
        h = max(32, (h + 31) / 32 * 32)

        val resized = Bitmap.createScaledBitmap(src, w, h, true)
        val buf = FloatBuffer.allocate(3 * h * w)
        val pixels = IntArray(w * h)
        resized.getPixels(pixels, 0, w, 0, 0, w, h)
        // 尺寸没变时 createScaledBitmap 会把原图本身返回，这时候不能回收，
        // 否则调用方传进来的图（还在循环里用）就被提前 recycle 了。
        if (resized !== src) resized.recycle()
        for (c in 0 until 3) {
            // 每个通道写在自己的那一段里；早期版本漏了 base，三个通道互相覆盖，
            // 只剩 B 通道有效，导致部分字（姜、料酒、生抽、盐）整框检测不到。
            val base = c * h * w
            for (i in pixels.indices) {
                val p = pixels[i]
                val v = when (c) {
                    0 -> (p shr 16) and 0xFF
                    1 -> (p shr 8) and 0xFF
                    else -> p and 0xFF
                }
                buf.put(base + i, ((v / 255f) - 0.5f) / 0.5f)
            }
        }
        buf.rewind()

        val input = OnnxTensor.createTensor(env, buf, longArrayOf(1, 3, h.toLong(), w.toLong()))
        val out = session.run(mapOf(session.inputNames.iterator().next() to input))
        val tensor = out[0] as OnnxTensor
        val shape = tensor.info.shape
        val oh = shape[2].toInt()
        val ow = shape[3].toInt()
        val fb = tensor.floatBuffer
        val prob = FloatArray(oh * ow)
        fb.get(prob)
        (input as? AutoCloseable)?.close()
        out.close()

        return boxesFromProb(prob, ow, oh, scale)
    }

    private fun boxesFromProb(prob: FloatArray, w: Int, h: Int, scale: Float): List<Box> {
        val bin = BooleanArray(w * h)
        for (i in bin.indices) bin[i] = prob[i] > detThresh
        // 3x3 膨胀，让断开的笔画连成整行。
        val dil = BooleanArray(w * h)
        for (y in 0 until h) {
            for (x in 0 until w) {
                if (!bin[y * w + x]) continue
                for (dy in -1..1) {
                    val ny = y + dy
                    if (ny < 0 || ny >= h) continue
                    for (dx in -1..1) {
                        val nx = x + dx
                        if (nx < 0 || nx >= w) continue
                        dil[ny * w + nx] = true
                    }
                }
            }
        }
        val seen = BooleanArray(w * h)
        val boxes = ArrayList<Box>()
        val stack = IntArray(w * h)
        val ptsX = IntArray(w * h)
        val ptsY = IntArray(w * h)
        for (start in dil.indices) {
            if (!dil[start] || seen[start]) continue
            var sp = 0
            var count = 0
            stack[sp++] = start
            seen[start] = true
            var scoreSum = 0f
            var scoreCount = 0
            while (sp > 0) {
                val p = stack[--sp]
                val py = p / w
                val px = p - py * w
                ptsX[count] = px
                ptsY[count] = py
                count++
                // 分数只统计膨胀前就命中的像素。膨胀是为了把断开的笔画连成一行，
                // 扩出来的一圈是背景（概率接近 0），算进去会把短行的平均分拉低：
                // 「4勺」「白就差不多了。」这类 2~7 个字的行周长占比高，
                // 分数被压到阈值以下就整个漏掉，长行却几乎不受影响。
                if (bin[p]) {
                    scoreSum += prob[p]
                    scoreCount++
                }
                for (dy in -1..1) {
                    val ny = py + dy
                    if (ny < 0 || ny >= h) continue
                    for (dx in -1..1) {
                        if (dx == 0 && dy == 0) continue
                        val nx = px + dx
                        if (nx < 0 || nx >= w) continue
                        val np = ny * w + nx
                        if (!dil[np] || seen[np]) continue
                        seen[np] = true
                        stack[sp++] = np
                    }
                }
            }
            val bx0 = ptsX.take(count).min() / scale
            val bx1 = ptsX.take(count).max() / scale
            val by0 = ptsY.take(count).min() / scale
            val by1 = ptsY.take(count).max() / scale
            fun note(reason: String, sc: Float) {
                if (detDropped.size < 200) {
                    detDropped.add(
                        OcrLine(
                            text = reason,
                            left = bx0,
                            // 分片内坐标 + 该片的纵向偏移 = 整图坐标
                            top = by0 + tileTopOffset,
                            right = bx1,
                            bottom = by1 + tileTopOffset,
                            score = sc,
                        )
                    )
                }
            }
            if (count < 20) { note("px<20", 0f); continue }
            if (scoreCount < 6) { note("hit<6", 0f); continue }
            val score = scoreSum / scoreCount
            if (score < boxThresh) { note("detScore", score); continue }
            val rect = minAreaRect(ptsX, ptsY, count)
            if (rect == null) { note("hull", score); continue }
            val expanded = unclip(rect)
            val pts = orderQuad(expanded.map { floatArrayOf(it[0] / scale, it[1] / scale) })
            boxes.add(Box(pts, score))
        }
        boxes.sortWith(compareBy({ it.points.minOf { p -> p[1] } }, { it.points.minOf { p -> p[0] } }))
        return boxes
    }

    /**
     * 把 4 点重排成 左上 → 右上 → 右下 → 左下。
     *
     * minAreaRect 拿凸包的每条边当 u 轴，边从右往左时 u 轴反向，
     * 四点就会变成「右上起」。cropQuad 是固定把第 0 个点映射到 (0,0) 的，
     * 顺序一错整行就被翻转过来，中文镜像后识别必出空串。
     * 真机上「排骨切段…」「排骨放入冷水焯一下…」等 8 行长正文就是这么丢的。
     */
    private fun orderQuad(pts: List<FloatArray>): List<FloatArray> {
        if (pts.size != 4) return pts
        val tl = pts.minByOrNull { it[0] + it[1] } ?: return pts
        val br = pts.maxByOrNull { it[0] + it[1] } ?: return pts
        val tr = pts.maxByOrNull { it[0] - it[1] } ?: return pts
        val bl = pts.minByOrNull { it[0] - it[1] } ?: return pts
        // 退化情况（四点重合或近似共线）保持原样，交给 cropQuad 判空
        if (tl === tr || tr === br || br === bl || bl === tl) return pts
        return listOf(tl, tr, br, bl)
    }

    /** 4 点，顺序：左上 右上 右下 左下。 */
    private fun minAreaRect(xs: IntArray, ys: IntArray, n: Int): List<FloatArray>? {
        val hull = convexHull(xs, ys, n) ?: return null
        var bestArea = Float.MAX_VALUE
        var best: List<FloatArray>? = null
        for (i in hull.indices) {
            val a = hull[i]
            val b = hull[(i + 1) % hull.size]
            val ex = b[0] - a[0]
            val ey = b[1] - a[1]
            val len = hypot(ex.toDouble(), ey.toDouble()).toFloat()
            if (len < 1e-3f) continue
            val ux = ex / len
            val uy = ey / len
            var minU = Float.MAX_VALUE
            var maxU = -Float.MAX_VALUE
            var minV = Float.MAX_VALUE
            var maxV = -Float.MAX_VALUE
            for (p in hull) {
                val u = p[0] * ux + p[1] * uy
                val v = -p[0] * uy + p[1] * ux
                if (u < minU) minU = u
                if (u > maxU) maxU = u
                if (v < minV) minV = v
                if (v > maxV) maxV = v
            }
            val area = (maxU - minU) * (maxV - minV)
            if (area < bestArea) {
                bestArea = area
                best = listOf(
                    floatArrayOf(ux * minU - uy * minV, uy * minU + ux * minV),
                    floatArrayOf(ux * maxU - uy * minV, uy * maxU + ux * minV),
                    floatArrayOf(ux * maxU - uy * maxV, uy * maxU + ux * maxV),
                    floatArrayOf(ux * minU - uy * maxV, uy * minU + ux * maxV),
                )
            }
        }
        return best
    }

    private fun convexHull(xs: IntArray, ys: IntArray, n: Int): List<FloatArray>? {
        if (n < 3) return null
        val pts = ArrayList<FloatArray>(n)
        for (i in 0 until n) pts.add(floatArrayOf(xs[i].toFloat(), ys[i].toFloat()))
        pts.sortWith(compareBy({ it[0] }, { it[1] }))
        fun cross(o: FloatArray, a: FloatArray, b: FloatArray): Float =
            (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

        val lower = ArrayList<FloatArray>()
        for (p in pts) {
            while (lower.size >= 2 && cross(lower[lower.size - 2], lower[lower.size - 1], p) <= 0) {
                lower.removeAt(lower.size - 1)
            }
            lower.add(p)
        }
        val upper = ArrayList<FloatArray>()
        for (i in pts.indices.reversed()) {
            val p = pts[i]
            while (upper.size >= 2 && cross(upper[upper.size - 2], upper[upper.size - 1], p) <= 0) {
                upper.removeAt(upper.size - 1)
            }
            upper.add(p)
        }
        lower.removeAt(lower.size - 1)
        upper.removeAt(upper.size - 1)
        lower.addAll(upper)
        return if (lower.size >= 3) lower else null
    }

    /** 按 PaddleOCR 的 unclip 公式把框往外扩。 */
    private fun unclip(rect: List<FloatArray>): List<FloatArray> {
        val w = hypot((rect[1][0] - rect[0][0]).toDouble(), (rect[1][1] - rect[0][1]).toDouble()).toFloat()
        val hgt = hypot((rect[2][0] - rect[1][0]).toDouble(), (rect[2][1] - rect[1][1]).toDouble()).toFloat()
        if (w <= 0.5f || hgt <= 0.5f) return rect
        val area = w * hgt
        val perimeter = 2 * (w + hgt)
        val distance = area * unclipRatio / perimeter
        val ux = (rect[1][0] - rect[0][0]) / w
        val uy = (rect[1][1] - rect[0][1]) / w
        val vx = (rect[3][0] - rect[0][0]) / hgt
        val vy = (rect[3][1] - rect[0][1]) / hgt
        val out = ArrayList<FloatArray>(4)
        out.add(floatArrayOf(rect[0][0] - ux * distance - vx * distance, rect[0][1] - uy * distance - vy * distance))
        out.add(floatArrayOf(rect[1][0] + ux * distance - vx * distance, rect[1][1] + uy * distance - vy * distance))
        out.add(floatArrayOf(rect[2][0] + ux * distance + vx * distance, rect[2][1] + uy * distance + vy * distance))
        out.add(floatArrayOf(rect[3][0] - ux * distance + vx * distance, rect[3][1] - uy * distance + vy * distance))
        return out
    }

    /** 把 4 点框按透视变换裁出来，坐标以整图为准（tileTop 是切片顶部）。 */
    private fun cropQuad(full: Bitmap, points: List<FloatArray>, tileTop: Int): Bitmap? {
        val w = hypot((points[1][0] - points[0][0]).toDouble(), (points[1][1] - points[0][1]).toDouble())
        val h = hypot((points[3][0] - points[0][0]).toDouble(), (points[3][1] - points[0][1]).toDouble())

        // 窄框左边补一段。
        //
        // 分片检测时框会整体右移：540 宽的图切成 1400 高，检测要先放大到 960 宽、
        // 再被 2000 长边压回 771，净放大 1.43 倍，数字笔画在插值里糊掉一截，
        // 框左边界从 339 挪到 351 —— 正好越过「200克」的「2」。
        // 同一块内容不切片时（净放大 1.78 倍）全部认得对，所以差的只是这十几个像素。
        // 用料的数量列、序号这类短词左边通常是一片空白或列间空隙，补回来是安全的。
        // 但不能碰到贴边的框：页面左边距只有二十来个像素，补出去会把边框线、
        // 噪点一起裁进来，认成「東淀粉水」这种。所以只在框离左边缘够远时才补。
        // 1.9.117 试过把「左侧有墨迹就铺过去」套在所有框上，行首序号
        // （`2、` `4、` `7、`）确实裁进来了，A5 的 8 条编号全回来；
        // 但 rec 的输入宽高比一变，整行结果跟着抖 —— B4 低清图丢了一条用料、
        // A4 海报的步骤被重排、C2 认出一个「蚝油伪」。
        // 所以正文框的裁剪范围一个字都不动，行首序号改成单独裁一小条认
        // （见 recognize() 里的行首补检），再交给 Dart 层按 y 合并回原行。
        val padL = if (w < 250 && points[0][0] > 120) min(24.0, w * 0.35) else 0.0
        val padLX = min(padL, max(0.0, points[0][0].toDouble())).toFloat()

        val ow = (w + padLX).toInt().coerceIn(4, 2000)
        val oh = h.toInt().coerceIn(4, 2000)
        if (ow < 4 || oh < 4) return null
        val out = Bitmap.createBitmap(ow, oh, Bitmap.Config.ARGB_8888)
        // 补出来的左条是空白，先刷白：透明像素在识别输入里会变成 RGB(0,0,0)
        out.eraseColor(0xFFFFFFFF.toInt())
        val src = FloatArray(8)
        for (i in 0 until 4) {
            // 左边两个点（0 左上、3 左下）向左挪，其余不动
            val shift = if (i == 0 || i == 3) padLX else 0f
            src[i * 2] = points[i][0] - shift
            src[i * 2 + 1] = points[i][1] + tileTop
        }
        val dst = floatArrayOf(
            padLX, 0f,
            padLX + w.toFloat(), 0f,
            padLX + w.toFloat(), oh.toFloat(),
            padLX, oh.toFloat(),
        )
        val matrix = android.graphics.Matrix()
        matrix.setPolyToPoly(src, 0, dst, 0, 4)
        val canvas = android.graphics.Canvas(out)
        canvas.drawBitmap(full, matrix, android.graphics.Paint().apply {
            isFilterBitmap = true
            isAntiAlias = true
        })
        return out
    }

    /**
     * 框左边外侧那个「可能被 det 漏掉的短标记」，返回它在原图上的横坐标 [左, 右]，
     * 找不到返回 null。
     *
     * A5 回锅肉那张 `2、` `4、` `7、` 三处，det 对「行首孤零零一个序号」几乎不响应
     * （概率整块压在阈值以下，`dropped` 里连记录都没有），框的左边界就落在序号右边，
     * 序号连图都没进裁剪，rec 认不出来，解析层就少 3 步。
     *
     * 三条判据：
     *  - 墨迹本身窄，≤1.2 行高（够一两个字）。海报上的 `准备食材` 有 3 个多行高，
     *    一并裁进来会把整个栏目标题拼进正文（A4 这么坏过）；
     *  - 离框边近，≤1.0 行高。两栏排版的栏间距通常一整行高以上，够不到；
     *  - 不贴图边，left ≥ 8px。
     *
     * 底色取这条行带亮度的中位数——一条行带里绝大多数像素是纸，
     * 亮底黑字和暗底白字都适用，不用分别判。
     */
    private fun inkMark(full: Bitmap, left: Int, top: Int, bottom: Int, lineH: Double): IntArray? {
        if (left < 8 || lineH < 6.0) return null
        val maxPad = min(lineH * 1.6, left - 4.0).toInt()
        if (maxPad < 6) return null
        val x0 = left - maxPad
        val y0 = top.coerceAtLeast(0)
        val y1 = bottom.coerceAtMost(full.height)
        val w = maxPad
        val h = y1 - y0
        if (w < 4 || h < 4) return null

        val px = IntArray(w * h)
        full.getPixels(px, 0, w, x0, y0, w, h)
        val span = inkSpan(px, w, h) ?: return null
        val a = span[0]
        val b = span[1]
        if (b - a + 1 > lineH * 1.2) return null
        // 墨迹右边界到框边的那段空白太大，就不是同一行里的东西了
        if (w - 1 - b > lineH * 1.0) return null
        return intArrayOf(x0 + a, x0 + b)
    }

    /**
     * 从右往左找最右边那一段连续墨迹，返回相对列号 [左, 右]；没有墨迹返回 null。
     * 笔画之间允许 4px 断点，免得把 `2、` 断成 `2` 和 `、` 两段。
     */
    private fun inkSpan(px: IntArray, w: Int, h: Int): IntArray? {
        val lum = IntArray(w * h)
        for (i in px.indices) {
            val p = px[i]
            val r = (p shr 16) and 0xFF
            val g = (p shr 8) and 0xFF
            val b = p and 0xFF
            lum[i] = (r * 299 + g * 587 + b * 114) / 1000
        }
        val sorted = lum.clone()
        sorted.sort()
        val bg = sorted[sorted.size / 2]
        val need = max(2, h / 8)

        fun colInk(x: Int): Boolean {
            var hits = 0
            for (y in 0 until h) if (abs(lum[y * w + x] - bg) > 64) hits++
            return hits >= need
        }

        var inkRight = -1
        for (x in w - 1 downTo 0) {
            if (colInk(x)) {
                inkRight = x
                break
            }
        }
        if (inkRight < 0) return null
        var inkLeft = inkRight
        var x = inkRight - 1
        var gap = 0
        while (x >= 0) {
            if (colInk(x)) {
                inkLeft = x
                gap = 0
            } else {
                gap++
                if (gap > 4) break
            }
            x--
        }
        return intArrayOf(inkLeft, inkRight)
    }

    /**
     * 从小条识别结果里挑出「行首序号」，统一成 `2、` 这种带顿号的形状，
     * 解析层的 _stepHeader 一定认。
     *
     * 左边常带着装饰线、项目符号被一起认进来（实际跑出过 `-2.`），先切掉再判。
     * 只收 1–2 位数字或圈码；其余（正文、栏目名）一律返回 null，交回正文那一框。
     */
    private fun cleanStepMark(s: String): String? {
        val t = s.trim().trimStart(
            '-', '—', '–', '·', '•', '|', '_', '~', '^', ':', '：', ' ', '\u3000'
        )
        if (t.isEmpty() || t.length > 4) return null
        val m = Regex("^([0-9０-９]{1,2}|[①-⑳])[ ]*([、.．。,，)）:：]?)").find(t) ?: return null
        val num = m.groupValues[1]
        val sep = m.groupValues[2]
        // 没分隔符的只有「一位数 + 没别的字」才当序号，避免把 `2个` 这种东西当前缀
        return if (sep.isEmpty()) {
            if (num.length == 1 && t.length <= 2) "$num、" else null
        } else {
            "$num、"
        }
    }

    // ---------- 识别 ----------

    /**
     * 短框的识别结果会抖：同一张「一壶」，输入宽 96 出「一款」(0.283)、
     * 100 出「一壶」(0.871)、103 只出一个「一」(0.598)。长行没这毛病。
     * 所以宽度不足 [shortBoxWidth] 的框用原图和左右各加 [padPx] 白边各认一次，
     * 取置信度高的那个。
     */
    private fun recognizeLine(bitmap: Bitmap): Triple<String, Float, String?> {
        if (rec == null) return Triple("", 0f, null)
        val ratio = bitmap.width.toFloat() / bitmap.height
        val w = (recHeight * ratio).toInt().coerceIn(8, maxRecWidth)
        var best = runRec(bitmap, w)
        var altNote: String? = null
        if (bitmap.width < shortBoxWidth) {
            val padded = Bitmap.createBitmap(
                bitmap.width + padPx * 2, bitmap.height, Bitmap.Config.ARGB_8888
            )
            val canvas = android.graphics.Canvas(padded)
            canvas.drawColor(0xFFFFFFFF.toInt())
            canvas.drawBitmap(bitmap, padPx.toFloat(), 0f, null)
            val w2 = (recHeight * padded.width.toFloat() / padded.height).toInt()
                .coerceIn(8, maxRecWidth)
            val alt = runRec(padded, w2)
            padded.recycle()
            // 按整句似然比，不能按逐字平均：两个各 0.75 的字输给一个 0.8 的字，
            // 结果就是「一壶」永远被「壶」压住。要求长候选赢 1.4 倍，
            // 否则「朴超市」会被 4 个字 0.77 的「界朴超市」挤掉。
            val bestTotal = best.first.length * best.second
            val altTotal = alt.first.length * alt.second
            if (altTotal > bestTotal * multiPickGain) {
                altNote = "pad0:" + best.first + "=" + fmt2(best.second)
                best = alt
            } else {
                altNote = "pad2:" + alt.first + "=" + fmt2(alt.second)
            }
        }
        return Triple(best.first, best.second, altNote)
    }

    private fun fmt2(v: Float): String = String.format(java.util.Locale.US, "%.2f", v)

    private fun runRec(bitmap: Bitmap, w: Int): Pair<String, Float> {
        val session = rec ?: return "" to 0f
        val scaled = Bitmap.createScaledBitmap(bitmap, w, recHeight, true)

        val buf = FloatBuffer.allocate(3 * recHeight * w)
        val pixels = IntArray(w * recHeight)
        scaled.getPixels(pixels, 0, w, 0, 0, w, recHeight)
        if (scaled !== bitmap) scaled.recycle()
        for (c in 0 until 3) {
            val base = c * recHeight * w
            for (i in pixels.indices) {
                val p = pixels[i]
                val v = when (c) {
                    0 -> (p shr 16) and 0xFF
                    1 -> (p shr 8) and 0xFF
                    else -> p and 0xFF
                }
                buf.put(base + i, ((v / 255f) - 0.5f) / 0.5f)
            }
        }
        buf.rewind()
        val input = OnnxTensor.createTensor(env, buf, longArrayOf(1, 3, recHeight.toLong(), w.toLong()))
        val out = session.run(mapOf(session.inputNames.iterator().next() to input))
        val tensor = out[0] as OnnxTensor
        val shape = tensor.info.shape
        val steps = shape[1].toInt()
        val classes = shape[2].toInt()
        val fb = tensor.floatBuffer
        val data = FloatArray(steps * classes)
        fb.get(data)
        (input as? AutoCloseable)?.close()
        out.close()

        val sb = StringBuilder()
        var last = -1
        var scoreSum = 0f
        var scoreCount = 0
        for (t in 0 until steps) {
            val off = t * classes
            var best = 0
            var bestV = data[off]
            for (c in 1 until classes) {
                val v = data[off + c]
                if (v > bestV) {
                    bestV = v
                    best = c
                }
            }
            if (best == last) continue
            last = best
            if (best == 0) continue
            val idx = best - 1
            if (idx < chars.size) sb.append(chars[idx])
            scoreSum += bestV
            scoreCount++
        }
        val score = if (scoreCount == 0) 0f else scoreSum / scoreCount
        return sb.toString() to score
    }

    /**
     * 去掉重叠切片带里的重复行。
     *
     * 同一行会被两片各认一次，两次结果未必一字不差（例如「葱」和「忽」），
     * 所以按位置判重、保留置信度高的那个，而不是要求文本相同。
     */
    private fun dedupe(lines: List<OcrLine>): List<OcrLine> {
        val sorted = lines.sortedWith(compareBy({ it.top }, { it.left }))
        val out = ArrayList<OcrLine>(sorted.size)
        for (l in sorted) {
            val idx = out.indexOfFirst {
                abs(it.top - l.top) < 20 && abs(it.left - l.left) < 20
            }
            if (idx < 0) {
                out.add(l)
            } else if (betterThan(l, out[idx])) {
                out[idx] = l
            }
        }
        return out
    }

    /**
     * 重叠区里的同一行，两片各出一次，选哪一条。
     *
     * 不能只看平均置信度。贴着片边缘的那次识别经常少吃一两个字，
     * 而字越少平均分越高：C1 那张的「200克」在上一片末尾只剩「00克」，
     * 0.95 分；下一片完整认出「200克」只有 0.88 分。按分数选就把首位数字丢了，
     * 解析层拿到的 qty 是 0。
     *
     * 改成按「字数 × 平均分」比，完整的那条赢；打平时才退回平均分。
     * 与 recognizeLine 里短框择优选法的口径一致。
     */
    private fun betterThan(a: OcrLine, b: OcrLine): Boolean {
        val ta = a.text.length * a.score
        val tb = b.text.length * b.score
        if (abs(ta - tb) > 1e-4f) return ta > tb
        return a.score > b.score
    }

    fun close() {
        synchronized(lock) {
            det?.close(); det = null
            rec?.close(); rec = null
            chars = emptyList()
        }
    }
}
