package com.yg.recipe_book

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val channelName = "yg/ocr"

    companion object {
        private const val REQ_NOTIFICATION = 1001
    }

    // OCR 单独一条线程：一张长截图要认十几秒，和备份/缩图挤在一条队列上时，
    // 用户点「备份」会像卡死一样没反应。ONNX session 本来也只能串行用。
    private val ocrWorker = Executors.newSingleThreadExecutor()

    // 备份、缩图互不阻塞，也不挡 OCR。
    private val ioWorker = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())
    private var engine: OcrEngine? = null

    // 1.9.129：系统「分享」（ACTION_SEND text/plain）进来的文本。
    // 冷启动时先存这里等 Dart 来取；运行中收到的新分享走 channel 直接推给 Dart。
    private var shareChannel: MethodChannel? = null
    private var pendingShare: String? = null

    private fun readShareText(intent: Intent?): String? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/")) return null
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
        return text.takeIf { it.isNotBlank() }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val text = readShareText(intent) ?: return
        // 同一次分享只消费一次：配置变化重建 Activity 时不会再导一遍
        intent.removeExtra(Intent.EXTRA_TEXT)
        val ch = shareChannel
        if (ch != null) {
            ch.invokeMethod("shared", text)
        } else {
            pendingShare = text
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "recognize" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("bad_args", "缺少图片路径", null)
                            return@setMethodCallHandler
                        }
                        ocrWorker.execute {
                            try {
                                val ocr = engine ?: OcrEngine(applicationContext) { done, total ->
                                    main.post {
                                        try {
                                            channel.invokeMethod(
                                                "progress",
                                                mapOf("done" to done, "total" to total),
                                            )
                                        } catch (_: Throwable) {
                                        }
                                    }
                                }.also { engine = it }
                                val res = ocr.recognize(path)
                                val payload = mapOf(
                                    "width" to res.width,
                                    "height" to res.height,
                                    "lines" to res.lines.map {
                                        mapOf(
                                            "text" to it.text,
                                            "left" to it.left.toDouble(),
                                            "top" to it.top.toDouble(),
                                            "right" to it.right.toDouble(),
                                            "bottom" to it.bottom.toDouble(),
                                            "score" to it.score.toDouble(),
                                            "tile" to it.tile,
                                            "alt" to it.alt,
                                        )
                                    },
                                    "droppedLines" to res.dropped.map {
                                        mapOf(
                                            "text" to it.text,
                                            "left" to it.left.toDouble(),
                                            "top" to it.top.toDouble(),
                                            "right" to it.right.toDouble(),
                                            "bottom" to it.bottom.toDouble(),
                                            "score" to it.score.toDouble(),
                                            "tile" to it.tile,
                                        )
                                    },
                                )
                                main.post { runCatching { result.success(payload) } }
                            } catch (t: Throwable) {
                                main.post { runCatching { result.error("ocr_failed", t.message ?: t.toString(), null) } }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // 备份文件落到 Download 目录，走 MediaStore，不需要存储权限。
        val backup = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yg/backup")
        backup.setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> {
                    val src = call.argument<String>("path")
                    val name = call.argument<String>("name")
                    if (src == null || name == null) {
                        result.error("bad_args", "缺少路径或文件名", null)
                    } else {
                        ioWorker.execute {
                            val where = BackupSaver.save(applicationContext, java.io.File(src), name)
                            main.post { runCatching { result.success(where) } }
                        }
                    }
                }
                "list" -> ioWorker.execute {
                    val names = BackupSaver.list(applicationContext)
                    main.post { runCatching { result.success(names) } }
                }
                "open" -> {
                    val name = call.argument<String>("name")
                    if (name == null) {
                        result.error("bad_args", "缺少备份文件名", null)
                    } else {
                        ioWorker.execute {
                            val path = BackupSaver.prepareRestore(applicationContext, name)
                            main.post { runCatching { result.success(path) } }
                        }
                    }
                }
                "delete" -> {
                    val names = call.argument<List<String>>("names") ?: emptyList()
                    ioWorker.execute {
                        val n = BackupSaver.delete(applicationContext, names)
                        main.post { runCatching { result.success(n) } }
                    }
                }
                else -> result.notImplemented()
            }
        }

        // 图片重编码：步骤图转 JPEG、封面裁缩略图
        val image = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yg/image")
        image.setMethodCallHandler { call, result ->
            val src = call.argument<String>("src")
            val dst = call.argument<String>("dst")
            if (src == null || dst == null) {
                result.error("bad_args", "缺少路径", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "toJpeg" -> ioWorker.execute {
                    val ok = ImageTool.toJpeg(
                        java.io.File(src),
                        java.io.File(dst),
                        call.argument<Int>("quality") ?: 85,
                        call.argument<Int>("maxSide") ?: 1600,
                    )
                    main.post { runCatching { result.success(ok) } }
                }
                "thumbnail" -> ioWorker.execute {
                    val ok = ImageTool.thumbnail(
                        java.io.File(src),
                        java.io.File(dst),
                        call.argument<Int>("side") ?: 400,
                        call.argument<Int>("quality") ?: 85,
                    )
                    main.post { runCatching { result.success(ok) } }
                }
                else -> result.notImplemented()
            }
        }

        // 局域网分享时用机型当设备名，两台手机在对方列表里分得清
        val device = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yg/device")
        device.setMethodCallHandler { call, result ->
            when (call.method) {
                "model" -> {
                    val brand = Build.BRAND ?: ""
                    val model = Build.MODEL ?: ""
                    val name = when {
                        model.isBlank() -> brand
                        brand.isBlank() -> model
                        model.lowercase().startsWith(brand.lowercase()) -> model
                        else -> brand + " " + model
                    }
                    result.success(name.trim())
                }
                else -> result.notImplemented()
            }
        }

        // 做菜计时的到点通知：切到后台时由系统闹钟接管，锁屏也能响
        val timer = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yg/timer")
        timer.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> {
                    // Android 13+ 通知要运行时授权；不给就算了，前台提醒照样能用
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        runCatching {
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_NOTIFICATION,
                            )
                        }
                    }
                    result.success(true)
                }
                "schedule" -> {
                    val id = call.argument<Int>("id")
                    val seconds = call.argument<Int>("seconds")
                    if (id == null || seconds == null) {
                        result.error("bad_args", "缺少 id 或秒数", null)
                    } else {
                        TimerAlarm.schedule(
                            applicationContext,
                            id,
                            seconds,
                            call.argument<String>("title") ?: "计时到点",
                            call.argument<String>("body") ?: "",
                            call.argument<Boolean>("silent") ?: false,
                        )
                        result.success(true)
                    }
                }
                "cancel" -> {
                    TimerAlarm.cancel(applicationContext, call.argument<Int>("id") ?: 0)
                    result.success(true)
                }
                "cancelAll" -> {
                    TimerAlarm.cancelAll(applicationContext)
                    result.success(true)
                }
                // 前台到点的提示音（Flutter 的 SystemSound.alert 在 Android 上是空操作）
                "sound" -> {
                    TimerAlarm.playSound(applicationContext)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // 1.9.129：系统「分享」入口。别的 App（如下厨房）点分享选本 App 时，
        // 启动 Intent 带着 ACTION_SEND + EXTRA_TEXT；这里存起来等 Dart 来取。
        pendingShare = readShareText(intent)
        val share = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yg/share")
        shareChannel = share
        share.setMethodCallHandler { call, result ->
            when (call.method) {
                "getSharedText" -> {
                    val text = pendingShare
                    pendingShare = null
                    if (text != null) {
                        // 取走就把启动 Intent 里的文本擦掉，避免重建 Activity 时重复触发导入
                        runCatching { intent?.removeExtra(Intent.EXTRA_TEXT) }
                    }
                    result.success(text)
                }
                // 1.9.151：把一道菜谱的纯文本交给系统分享选择器（ACTION_SEND）。
                "shareText" -> {
                    val text = call.argument<String>("text")?.trim()
                    if (text.isNullOrEmpty()) {
                        result.error("bad_args", "缺少分享文本", null)
                        return@setMethodCallHandler
                    }
                    val title = call.argument<String>("title")?.trim().orEmpty()
                    try {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                            if (title.isNotEmpty()) putExtra(Intent.EXTRA_SUBJECT, title)
                        }
                        val chooser = Intent.createChooser(
                            send,
                            if (title.isEmpty()) "分享菜谱" else "分享「" + title + "」"
                        )
                        chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(chooser)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("share_failed", e.message ?: "无法打开系统分享", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        // 不能直接 engine.close()：worker 上可能正在 session.run，
        // 释放 ONNX session 时并发跑推理属于未定义行为，真机上会崩。
        // 把 close 排进 OCR 队列尾部，前面的识别跑完才释放；
        // shutdown() 允许队列里的任务继续执行完。
        val e = engine
        engine = null
        if (e != null) {
            ocrWorker.execute {
                try {
                    e.close()
                } catch (_: Throwable) {
                }
            }
        }
        ocrWorker.shutdown()
        ioWorker.shutdown()
        super.onDestroy()
    }
}
