package com.pocketsuite.app.notes

import com.pocketsuite.app.core.SearchHit
import com.pocketsuite.app.core.SuiteStore
import org.json.JSONArray
import org.json.JSONObject

data class CheckItem(val id: Long, val text: String, val done: Boolean)

data class Note(
    val id: Long,
    val title: String = "",
    val body: String = "",
    val checklist: Boolean = false,
    val items: List<CheckItem> = emptyList(),
    val folder: String = "",
    val tags: String = "",
    val updated: Long = 0L
) {
    val isEmpty: Boolean
        get() = title.isBlank() && body.isBlank() && items.all { it.text.isBlank() }

    fun tagList(): List<String> =
        tags.split(",").map { it.trim() }.filter { it.isNotEmpty() }.distinct()

    fun matches(query: String): Boolean =
        title.contains(query, true) || body.contains(query, true) ||
            folder.contains(query, true) || tags.contains(query, true) ||
            items.any { it.text.contains(query, true) }

    /** Turns lines of text into tick boxes, or tick boxes back into lines. Ticks are kept. */
    fun switchType(): Note =
        if (checklist) {
            copy(
                checklist = false,
                body = items.joinToString("\n") { (if (it.done) "[x] " else "") + it.text },
                items = emptyList()
            )
        } else {
            val start = System.currentTimeMillis()
            val lines = body.split("\n").filter { it.isNotBlank() }
            copy(
                checklist = true,
                body = "",
                items = lines.mapIndexed { i, line ->
                    CheckItem(start + i, line.removePrefix("[x] "), line.startsWith("[x] "))
                }
            )
        }
}

/** Notes are saved as JSON text under one key, so backups include them. */
object NoteStore {
    private const val KEY = "notes.all"

    fun load(): List<Note> {
        val text = SuiteStore.get(KEY) ?: return emptyList()
        val array = JSONArray(text)
        return (0 until array.length()).map { n ->
            val o = array.getJSONObject(n)
            val list = o.optJSONArray("items") ?: JSONArray()
            Note(
                id = o.getLong("id"),
                title = o.optString("title"),
                body = o.optString("body"),
                checklist = o.optBoolean("checklist"),
                items = (0 until list.length()).map { i ->
                    val c = list.getJSONObject(i)
                    CheckItem(c.getLong("id"), c.optString("text"), c.optBoolean("done"))
                },
                folder = o.optString("folder"),
                tags = o.optString("tags"),
                updated = o.optLong("updated")
            )
        }
    }

    /** Saves a note. A note with nothing in it is removed instead. */
    fun save(note: Note) {
        val others = load().filter { it.id != note.id }
        write(if (note.isEmpty) others else others + note.copy(updated = System.currentTimeMillis()))
    }

    fun delete(id: Long) {
        write(load().filter { it.id != id })
    }

    private fun write(notes: List<Note>) {
        val array = JSONArray()
        for (note in notes) {
            val list = JSONArray()
            for (c in note.items) {
                list.put(JSONObject().put("id", c.id).put("text", c.text).put("done", c.done))
            }
            array.put(
                JSONObject()
                    .put("id", note.id)
                    .put("title", note.title)
                    .put("body", note.body)
                    .put("checklist", note.checklist)
                    .put("items", list)
                    .put("folder", note.folder)
                    .put("tags", note.tags)
                    .put("updated", note.updated)
            )
        }
        SuiteStore.put(KEY, array.toString())
    }
}

fun noteHits(query: String): List<SearchHit> =
    NoteStore.load().filter { it.matches(query) }.map { note ->
        val name = note.title.ifBlank {
            if (note.checklist) note.items.firstOrNull()?.text.orEmpty() else note.body
        }
        SearchHit("Notes", name.take(80))
    }