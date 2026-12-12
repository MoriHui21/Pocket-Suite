package com.pocketsuite.app.planner

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.pocketsuite.app.core.SuiteStore

/** Woken by Android, even when the app is closed. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        SuiteStore.init(context)
        if (intent.action == Reminders.ACTION_FIRE) {
            Reminders.fire(context, intent.getLongExtra("id", 0L))
        } else if (intent.action == FocusTimer.ACTION_END) {
            FocusTimer.fire(context)
        } else {
            Reminders.rescheduleAll(context)
        }
    }
}
