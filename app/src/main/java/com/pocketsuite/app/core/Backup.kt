package com.pocketsuite.app.core

import android.content.Context
import org.json.JSONObject

/** Turns all app data into one text file, and puts it back again. */
object Backup {
    private const val APP = "PocketSuite"
    private const val VERSION = 1

    fun build(context: Context): String {
        val root = JSONObject()
        root.put("app", APP)
        root.put("version", VERSION)
        root.put("created", System.currentTimeMillis())

        val settings = JSONObject()
        val sp = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        if (sp.contains("dark")) settings.put("dark", sp.getBoolean("dark", false))
        root.put("settings", settings)

        val data = JSONObject()
        for ((k, v) in SuiteStore.all()) data.put(k, v)
        root.put("data", data)

        return root.toString(2)
    }

    /** Returns null when it worked, or a plain-language error message. */
    fun restore(context: Context, text: String): String? {
        val root = try {
            JSONObject(text)
        } catch (e: Exception) {
            return "That file is not a Pocket Suite backup."
        }
        if (root.optString("app") != APP) return "That file is not a Pocket Suite backup."
        if (root.optInt("version", 0) > VERSION) return "This backup was made by a newer version of the app."
        val data = root.optJSONObject("data") ?: return "The backup file has no data in it."

        val map = HashMap<String, String>()
        val keys = data.keys()
        while (keys.hasNext()) {
            val k = keys.next()
            map[k] = data.getString(k)
        }
        SuiteStore.replaceAll(map)

        val settings = root.optJSONObject("settings")
        if (settings != null && settings.has("dark")) {
            context.getSharedPreferences("settings", Context.MODE_PRIVATE)
                .edit().putBoolean("dark", settings.getBoolean("dark")).apply()
        }
        return null
    }
}