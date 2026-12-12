package com.pocketsuite.app.planner

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.pocketsuite.app.MainActivity
import com.pocketsuite.app.R

/** Sets phone alarms for tasks and shows the notification when one goes off. */
object Reminders {
    const val ACTION_FIRE = "com.pocketsuite.app.REMIND"
    private const val CHANNEL = "reminders"

    private fun pending(context: Context, id: Long): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java)
            .setAction(ACTION_FIRE)
            .setData(Uri.parse("pocketsuite://task/$id"))
            .putExtra("id", id)
        return PendingIntent.getBroadcast(
            context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun schedule(context: Context, task: Task) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = pending(context, task.id)
        if (task.done || task.remindAt <= 0L) {
            alarms.cancel(intent)
            return
        }
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
        if (exact) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, task.remindAt, intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, task.remindAt, intent)
        }
    }

    fun cancel(context: Context, id: Long) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.cancel(pending(context, id))
        NotificationManagerCompat.from(context).cancel(id.toString(), 0)
    }

    /** Alarms are lost when the phone restarts, so set them all again. */
    fun rescheduleAll(context: Context) {
        for (task in TaskStore.load()) schedule(context, task)
        FocusTimer.reschedule(context)
    }

    fun fire(context: Context, id: Long) {
        val task = TaskStore.find(id) ?: return
        val now = System.currentTimeMillis()
        // Ignore old alarms left over from an edit or a restore.
        if (task.done || task.remindAt <= 0L || task.remindAt > now + 60_000) return

        show(context, task)

        val next = if (task.repeat == REPEAT_NONE) 0L
        else nextOccurrence(task.start, task.repeat, maxOf(now, task.remindAt))
        val updated = task.copy(remindAt = next)
        TaskStore.upsert(updated)
        schedule(context, updated)
    }

    private fun show(context: Context, task: Task) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Task reminders", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_reminder)
            .setContentTitle(task.title)
            .setContentText("Task reminder")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(task.id.toString(), 0, notification)
        } catch (e: SecurityException) {
            // Notifications are not allowed. The Planner screen warns about this.
        }
    }
}
