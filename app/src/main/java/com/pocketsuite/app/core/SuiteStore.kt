package com.pocketsuite.app.core

import android.content.Context
import android.content.SharedPreferences

/**
 * The one shared place where mini-apps keep their data.
 * Each value is a text string (later chats store JSON text in it).
 * Keys look like "planner.tasks" or "test.item".
 * Everything in here is included in backups.
 */
object SuiteStore {
    private var prefs: SharedPreferences? = null

    fun init(context: Context) {
        if (prefs == null) {
            prefs = context.applicationContext.getSharedPreferences("suite_data", Context.MODE_PRIVATE)
        }
    }

    private fun p(): SharedPreferences = prefs ?: error("SuiteStore.init was not called")

    fun get(key: String): String? = p().getString(key, null)

    fun put(key: String, value: String) {
        p().edit().putString(key, value).apply()
    }

    fun remove(key: String) {
        p().edit().remove(key).apply()
    }

    fun all(): Map<String, String> {
        val out = HashMap<String, String>()
        for ((k, v) in p().all) {
            if (v is String) out[k] = v
        }
        return out
    }

    /** Throws away everything and stores exactly this map (used by restore). */
    fun replaceAll(map: Map<String, String>) {
        val e = p().edit()
        e.clear()
        for ((k, v) in map) e.putString(k, v)
        e.commit()
    }
}