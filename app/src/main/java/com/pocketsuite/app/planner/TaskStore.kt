package com.pocketsuite.app.planner

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.pocketsuite.app.core.SearchHit
import com.pocketsuite.app.core.SuiteStore
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

const val REPEAT_NONE = 0
const val REPEAT_DAILY = 1
const val REPEAT_WEEKLY = 2
const val REPEAT_MONTHLY = 3

val repeatNames = listOf("Does not repeat", "Every day", "Every week", "Every month")

/**
 * start = the first date and time chosen, due = the one shown now,
 * remindAt = when the next notification should happen. 0 means none.
 */
data class Task(
    val id: Long,
    val title: String,
    val start: Long = 0L,
    val due: Long = 0L,
    val remindAt: Long = 0L,
    val repeat: Int = REPEAT_NONE,
    val done: Boolean = false
)

object TaskStore {
    private const val KEY = "planner.tasks"

    /** Goes up on every save, so the screen knows to redraw. */
    var version by mutableStateOf(0)
        private set

    fun load(): List<Task> {
        val text = SuiteStore.get(KEY) ?: return emptyList()
        return try {
            val array = JSONArray(text)
            (0 until array.length()).map { i ->
                val o = array.getJSONObject(i)
                Task(
                    id = o.getLong("id"),
                    title = o.getString("title"),
                    start = o.optLong("start"),
                    due = o.optLong("due"),
                    remindAt = o.optLong("remindAt"),
                    repeat = o.optInt("repeat"),
                    done = o.optBoolean("done")
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun save(tasks: List<Task>) {
        val array = JSONArray()
        for (t in tasks) {
            array.put(
                JSONObject()
                    .put("id", t.id)
                    .put("title", t.title)
                    .put("start", t.start)
                    .put("due", t.due)
                    .put("remindAt", t.remindAt)
                    .put("repeat", t.repeat)
                    .put("done", t.done)
            )
        }
        SuiteStore.put(KEY, array.toString())
        version++
    }

    fun find(id: Long): Task? = load().firstOrNull { it.id == id }

    /** Adds the task, or replaces the one with the same id. */
    fun upsert(task: Task) {
        val tasks = load()
        if (tasks.any { it.id == task.id }) {
            save(tasks.map { if (it.id == task.id) task else it })
        } else {
            save(tasks + task)
        }
    }

    fun delete(id: Long) {
        save(load().filter { it.id != id })
    }
}

/** The first repeat of this task that is later than the given time. */
fun nextOccurrence(start: Long, repeat: Int, after: Long): Long {
    val field = when (repeat) {
        REPEAT_DAILY -> Calendar.DAY_OF_MONTH
        REPEAT_WEEKLY -> Calendar.WEEK_OF_YEAR
        REPEAT_MONTHLY -> Calendar.MONTH
        else -> return 0L
    }
    var n = 0
    while (true) {
        // Always count from the start, so "the 31st" does not slowly drift to "the 28th".
        val c = Calendar.getInstance()
        c.timeInMillis = start
        c.add(field, n)
        if (c.timeInMillis > after) return c.timeInMillis
        n++
    }
}

fun formatWhen(time: Long): String =
    SimpleDateFormat("EEE d MMM yyyy, HH:mm", Locale.UK).format(Date(time))

fun plannerHits(query: String): List<SearchHit> =
    TaskStore.load()
        .filter { it.title.contains(query, ignoreCase = true) }
        .map { SearchHit("Planner", if (it.done) "${it.title} (done)" else it.title) }
