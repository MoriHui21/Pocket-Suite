package com.pocketsuite.app.planner

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.pocketsuite.app.MainActivity
import com.pocketsuite.app.R
import com.pocketsuite.app.core.SuiteStore
import org.json.JSONObject

/**
 * A focus and break timer. It stores the time it will end, not a countdown,
 * so it stays right when the app is closed.
 * Lengths and the daily count go in SuiteStore (backed up).
 * The running timer is kept apart, so a restore never brings back an old one.
 */
object FocusTimer {
    const val ACTION_END = "com.pocketsuite.app.FOCUS_END"
    private const val CHANNEL = "focus"
    private const val LENGTHS = "planner.focus"
    private const val LOG = "planner.focus.log"

    /** Goes up on every change, so the screen knows to redraw. */
    var version by mutableStateOf(0)
        private set

    private fun state(context: Context) =
        context.getSharedPreferences("focus", Context.MODE_PRIVATE)

    private fun json(key: String): JSONObject = try {
        JSONObject(SuiteStore.get(key) ?: "{}")
    } catch (e: Exception) {
        JSONObject()
    }

    fun minutes(onBreak: Boolean): Int =
        if (onBreak) json(LENGTHS).optInt("break", 5) else json(LENGTHS).optInt("focus", 25)

    fun setMinutes(onBreak: Boolean, value: Int) {
        val o = json(LENGTHS).put(if (onBreak) "break" else "focus", value.coerceIn(1, 120))
        SuiteStore.put(LENGTHS, o.toString())
        version++
    }

    fun doneToday(): Int = json(LOG).optInt(dayKey(System.currentTimeMillis()), 0)

    fun onBreak(context: Context): Boolean = state(context).getBoolean("break", false)

    /** When the running timer ends, or 0 if it is not running. */
    fun endsAt(context: Context): Long = state(context).getLong("end", 0L)

    /** Time left on a paused timer, or 0 if it is not paused. */
    fun pausedLeft(context: Context): Long = state(context).getLong("left", 0L)

    fun start(context: Context) {
        val left = pausedLeft(context).takeIf { it > 0L } ?: (minutes(onBreak(context)) * 60_000L)
        state(context).edit()
            .putLong("end", System.currentTimeMillis() + left)
            .remove("left")
            .apply()
        NotificationManagerCompat.from(context).cancel(CHANNEL, 1)
        reschedule(context)
        version++
    }

    fun pause(context: Context) {
        val left = (endsAt(context) - System.currentTimeMillis()).coerceAtLeast(1L)
        alarms(context).cancel(pending(context))
        state(context).edit().putLong("left", left).remove("end").apply()
        version++
    }

    /** Stops the timer. Pass true to line up a break next, false for focus. */
    fun reset(context: Context, breakNext: Boolean) {
        alarms(context).cancel(pending(context))
        state(context).edit().remove("end").remove("left").putBoolean("break", breakNext).apply()
        version++
    }

    private fun alarms(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 1,
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_END),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    fun reschedule(context: Context) {
        val end = endsAt(context)
        if (end <= 0L) return
        val manager = alarms(context)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, end, pending(context))
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, end, pending(context))
        }
    }

    fun fire(context: Context) {
        val end = endsAt(context)
        if (end <= 0L || end > System.currentTimeMillis() + 1_000L) return
        val wasBreak = onBreak(context)
        if (!wasBreak) {
            val day = dayKey(end)
            val log = json(LOG)
            SuiteStore.put(LOG, log.put(day, log.optInt(day, 0) + 1).toString())
        }
        reset(context, !wasBreak)
        show(context, if (wasBreak) "Break over" else "Focus time over")
    }

    private fun show(context: Context, title: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Focus timer", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_reminder)
            .setContentTitle(title)
            .setContentText("Focus timer")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(CHANNEL, 1, notification)
        } catch (e: SecurityException) {
            // Notifications are not allowed. The Focus screen warns about this.
        }
    }
}
