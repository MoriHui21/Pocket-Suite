package com.pocketsuite.app.core

import android.app.KeyguardManager
import android.content.Context

/** Remembers whether the app lock is on. The lock itself uses the phone's own screen lock. */
object AppLock {
    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences("settings", Context.MODE_PRIVATE).getBoolean("lock", false)

    fun setEnabled(context: Context, on: Boolean) {
        context.getSharedPreferences("settings", Context.MODE_PRIVATE)
            .edit().putBoolean("lock", on).apply()
    }

    fun phoneHasScreenLock(context: Context): Boolean {
        val km = context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        return km.isDeviceSecure
    }
}