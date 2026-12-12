package com.pocketsuite.app.planner

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.pocketsuite.app.core.SearchHit
import com.pocketsuite.app.core.SuiteStore
import org.json.JSONArray
import org.json.JSONObject

/** days holds the dates the habit was ticked, such as 2026-12-31. */
data class Habit(val id: Long, val name: String, val days: Set<String> = emptySet())

object HabitStore {
    private const val KEY = "planner.habits"

    /** Goes up on every save, so the screen knows to redraw. */
    var version by mutableStateOf(0)
        private set

    fun load(): List<Habit> {
        val text = SuiteStore.get(KEY) ?: return emptyList()
        return try {
            val array = JSONArray(text)
            (0 until array.length()).map { i ->
                val o = array.getJSONObject(i)
                val d = o.getJSONArray("days")
                Habit(
                    id = o.getLong("id"),
                    name = o.getString("name"),
                    days = (0 until d.length()).map { d.getString(it) }.toSet()
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun save(habits: List<Habit>) {
        val array = JSONArray()
        for (h in habits) {
            array.put(
                JSONObject()
                    .put("id", h.id)
                    .put("name", h.name)
                    .put("days", JSONArray(h.days.sorted()))
            )
        }
        SuiteStore.put(KEY, array.toString())
        version++
    }

    fun upsert(habit: Habit) {
        val habits = load()
        if (habits.any { it.id == habit.id }) {
            save(habits.map { if (it.id == habit.id) habit else it })
        } else {
            save(habits + habit)
        }
    }

    fun delete(id: Long) {
        save(load().filter { it.id != id })
    }
}

/** Days in a row, ending today. An unticked today does not break it yet. */
fun streak(habit: Habit): Int {
    var back = if (dayKey(middayFromToday(0)) in habit.days) 0 else 1
    var count = 0
    while (dayKey(middayFromToday(-back)) in habit.days) {
        count++
        back++
    }
    return count
}

fun habitHits(query: String): List<SearchHit> =
    HabitStore.load()
        .filter { it.name.contains(query, ignoreCase = true) }
        .map { SearchHit("Planner", "Habit: ${it.name}") }
