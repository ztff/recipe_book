package com.yg.recipe_book

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper

private const val EXTRA_ID = "id"
private const val EXTRA_TITLE = "title"
private const val EXTRA_BODY = "body"
private const val EXTRA_SILENT = "silent"

private const val CHANNEL_ALOUD = "cook_timer_aloud"
private const val CHANNEL_SILENT = "cook_timer_silent"

/**
 * 做菜计时的到点提醒：系统闹钟 + 通知。
 *
 * 前台不用它（页面里的 ticker 会自己提醒），只在应用切到后台时排一个闹钟，
 * 这样锁屏、应用被系统冻结也能响。回到前台立刻全撤，避免响两次。
 */
object TimerAlarm {

    /**
     * 撤闹钟时要按 requestCode 匹配，所以固定扫一段 id。
     * 步骤数不会超过这个范围（菜谱最多几十步），扫一遍开销可以忽略。
     */
    private val knownIds = 0..49

    fun schedule(
        ctx: Context,
        id: Int,
        seconds: Int,
        title: String,
        body: String,
        silent: Boolean,
    ) {
        if (seconds <= 0) return
        ensureChannels(ctx)
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = System.currentTimeMillis() + seconds * 1000L
        val pi = alarmPending(ctx, id, title, body, silent)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            } else {
                @Suppress("DEPRECATION")
                am.setExact(AlarmManager.RTC_WAKEUP, at, pi)
            }
        } catch (t: Throwable) {
            // Android 12+ 没给「精确闹钟」权限时会被拒。退一步用允许休眠的
            // 近似闹钟：可能被系统挪后一点，但总比完全不提醒强。
            runCatching { am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi) }
        }
    }

    fun cancel(ctx: Context, id: Int) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        runCatching { am.cancel(alarmPending(ctx, id, "", "", false)) }
    }

    fun cancelAll(ctx: Context) {
        for (id in knownIds) cancel(ctx, id)
        // 退出做菜页时把还在响的那一段也掐掉
        activeRingtone?.let { runCatching { it.stop() } }
        activeRingtone = null
    }

    /**
     * 前台到点的提示音。
     *
     * 为什么不用 Flutter 的 `SystemSound.play(alert)`：那是桌面平台专有的，
     * Android 和 iOS 上被引擎直接忽略（见 flutter/lib/src/services/system_sound.dart
     * 里 `SystemSoundType.alert` 的注释）。设置里明明写着「计时到点响提示音」，
     * 实机到点只有震动、没有一声响（1.9.118 巡检发现）。
     *
     * 这里借系统的闹铃铃声播一小段（2.5 秒后自己停）：走 USAGE_ALARM 声道，
     * 勿扰模式下照样出声、音量也不受媒体音量影响，跟真正的计时器一致。
     */
    fun playSound(ctx: Context) {
        runCatching {
            activeRingtone?.let { runCatching { it.stop() } }
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                ?: return
            val ringtone = RingtoneManager.getRingtone(ctx, uri) ?: return
            ringtone.audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            ringtone.play()
            activeRingtone = ringtone
            Handler(Looper.getMainLooper()).postDelayed({
                runCatching { ringtone.stop() }
                if (activeRingtone === ringtone) activeRingtone = null
            }, 2500)
        }
    }

    /** 正在响的那一段，重复到点时先掐掉上一段，别叠着响。 */
    private var activeRingtone: Ringtone? = null

    fun show(ctx: Context, id: Int, title: String, body: String, silent: Boolean) {
        ensureChannels(ctx)
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val open = PendingIntent.getActivity(
            ctx,
            id,
            Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(ctx, if (silent) CHANNEL_SILENT else CHANNEL_ALOUD)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(ctx)
        }
        builder
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(open)
            .setWhen(System.currentTimeMillis())
        runCatching { nm.notify(id, builder.build()) }
    }

    /**
     * 闹钟和通知都用这一个 PendingIntent 的 requestCode，
     * 所以 cancel 只拿 id 就能对上。
     */
    private fun alarmPending(
        ctx: Context,
        id: Int,
        title: String,
        body: String,
        silent: Boolean,
    ): PendingIntent {
        val intent = Intent(ctx, TimerAlarmReceiver::class.java).apply {
            // action 带上 id：不同计时器必须是不同的 PendingIntent，
            // 否则同类比较会把它们当成同一个，后面的覆盖前面的。
            action = "com.yg.recipe_book.TIMER_$id"
            putExtra(EXTRA_ID, id)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
            putExtra(EXTRA_SILENT, silent)
        }
        return PendingIntent.getBroadcast(
            ctx,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun ensureChannels(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ALOUD) == null) {
            val ch = NotificationChannel(
                CHANNEL_ALOUD,
                "计时到点",
                NotificationManager.IMPORTANCE_HIGH,
            )
            ch.description = "做菜时某个步骤的倒计时结束"
            ch.enableVibration(true)
            nm.createNotificationChannel(ch)
        }
        if (nm.getNotificationChannel(CHANNEL_SILENT) == null) {
            val ch = NotificationChannel(
                CHANNEL_SILENT,
                "计时到点（静音）",
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            ch.description = "关了提示音和震动时用，只弹一条通知"
            ch.setSound(null, null)
            ch.enableVibration(false)
            nm.createNotificationChannel(ch)
        }
    }
}

class TimerAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(EXTRA_ID, 0)
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "计时到点"
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        val silent = intent.getBooleanExtra(EXTRA_SILENT, false)
        runCatching { TimerAlarm.show(context, id, title, body, silent) }
    }
}
