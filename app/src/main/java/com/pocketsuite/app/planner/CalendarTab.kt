package com.pocketsuite.app.planner

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** A day written as 2026-12-31, used to compare days and to save ticks. */
fun dayKey(time: Long): String {
    val c = Calendar.getInstance()
    c.timeInMillis = time
    return String.format(
        Locale.US, "%04d-%02d-%02d",
        c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH)
    )
}

/** Midday today, moved by a number of days. Midday avoids clock-change surprises. */
fun middayFromToday(days: Int): Long {
    val c = Calendar.getInstance()
    c.set(Calendar.HOUR_OF_DAY, 12)
    c.add(Calendar.DAY_OF_MONTH, days)
    return c.timeInMillis
}

/** Which days between from and to have which tasks, including future repeats. */
private fun tasksByDay(tasks: List<Task>, from: Long, to: Long): Map<String, List<Task>> {
    val out = HashMap<String, MutableList<Task>>()
    fun add(time: Long, task: Task) {
        if (time >= from && time < to) out.getOrPut(dayKey(time)) { mutableListOf() }.add(task)
    }
    for (task in tasks) {
        if (task.due <= 0L) continue
        add(task.due, task)
        if (task.repeat != REPEAT_NONE && !task.done) {
            var next = nextOccurrence(task.start, task.repeat, maxOf(task.due, from - 1))
            while (next in 1 until to) {
                add(next, task)
                next = nextOccurrence(task.start, task.repeat, next)
            }
        }
    }
    return out
}

/** The time a new task starts with when added from the calendar. */
private fun defaultDue(day: Long): Long {
    val c = Calendar.getInstance()
    c.timeInMillis = day
    c.set(Calendar.HOUR_OF_DAY, 9)
    c.set(Calendar.MINUTE, 0)
    c.set(Calendar.SECOND, 0)
    c.set(Calendar.MILLISECOND, 0)
    val now = System.currentTimeMillis()
    if (c.timeInMillis <= now && dayKey(day) == dayKey(now)) {
        val later = now + 3_600_000L
        if (dayKey(later) == dayKey(now)) return later
        c.set(Calendar.HOUR_OF_DAY, 23)
        c.set(Calendar.MINUTE, 59)
    }
    return c.timeInMillis
}

@Composable
fun CalendarTab(tasks: List<Task>, onAdd: (Long) -> Unit, onEdit: (Task) -> Unit) {
    val context = LocalContext.current
    var selected by rememberSaveable { mutableStateOf(middayFromToday(0)) }

    val first = Calendar.getInstance()
    first.timeInMillis = selected
    first.set(Calendar.DAY_OF_MONTH, 1)
    first.set(Calendar.HOUR_OF_DAY, 0)
    first.set(Calendar.MINUTE, 0)
    first.set(Calendar.SECOND, 0)
    first.set(Calendar.MILLISECOND, 0)
    val nextMonth = first.clone() as Calendar
    nextMonth.add(Calendar.MONTH, 1)

    val days = first.getActualMaximum(Calendar.DAY_OF_MONTH)
    val blanks = (first.get(Calendar.DAY_OF_WEEK) + 5) % 7 // weeks start on Monday
    val byDay = tasksByDay(tasks, first.timeInMillis, nextMonth.timeInMillis)
    val today = dayKey(System.currentTimeMillis())
    val selectedKey = dayKey(selected)
    val chosen = byDay[selectedKey].orEmpty()

    fun timeOf(day: Int): Long {
        val c = first.clone() as Calendar
        c.set(Calendar.DAY_OF_MONTH, day)
        c.set(Calendar.HOUR_OF_DAY, 12)
        return c.timeInMillis
    }

    fun moveMonth(by: Int) {
        val c = first.clone() as Calendar
        c.add(Calendar.MONTH, by)
        c.set(Calendar.HOUR_OF_DAY, 12)
        selected = c.timeInMillis
    }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { moveMonth(-1) }) { Text("Earlier") }
                Text(
                    SimpleDateFormat("MMMM yyyy", Locale.UK).format(Date(first.timeInMillis)),
                    Modifier.weight(1f),
                    textAlign = TextAlign.Center,
                    style = MaterialTheme.typography.titleLarge
                )
                TextButton(onClick = { moveMonth(1) }) { Text("Later") }
            }
        }
        item {
            Column {
                Row {
                    listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun").forEach {
                        Text(
                            it, Modifier.weight(1f), textAlign = TextAlign.Center,
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                }
                val cells = List(blanks) { 0 } + (1..days).toList()
                cells.chunked(7).forEach { week ->
                    Row {
                        for (i in 0 until 7) {
                            val day = week.getOrElse(i) { 0 }
                            if (day == 0) {
                                Spacer(Modifier.weight(1f))
                            } else {
                                val key = dayKey(timeOf(day))
                                val isSelected = key == selectedKey
                                val textColor = when {
                                    isSelected -> MaterialTheme.colorScheme.onPrimary
                                    key == today -> MaterialTheme.colorScheme.primary
                                    else -> MaterialTheme.colorScheme.onBackground
                                }
                                Column(
                                    Modifier
                                        .weight(1f)
                                        .height(48.dp)
                                        .padding(2.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(
                                            if (isSelected) MaterialTheme.colorScheme.primary
                                            else MaterialTheme.colorScheme.background
                                        )
                                        .clickable { selected = timeOf(day) },
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Text(day.toString(), color = textColor)
                                    if (byDay.containsKey(key)) {
                                        Box(Modifier.size(6.dp).clip(CircleShape).background(textColor))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        item {
            Text(
                SimpleDateFormat("EEEE d MMMM", Locale.UK).format(Date(selected)),
                style = MaterialTheme.typography.titleMedium
            )
        }
        item {
            Button(onClick = { onAdd(defaultDue(selected)) }, modifier = Modifier.fillMaxWidth()) {
                Text("Add task on this day")
            }
        }
        if (chosen.isEmpty()) item { Text("Nothing on this day.") }
        items(chosen, key = { it.id }) { task ->
            if (dayKey(task.due) == selectedKey) {
                TaskRow(task, onToggle = { setTaskDone(context, task, it) }, onClick = { onEdit(task) })
            } else {
                // A later repeat: it cannot be ticked until its turn comes.
                Card(onClick = { onEdit(task) }) {
                    Column(Modifier.fillMaxWidth().padding(14.dp)) {
                        Text(task.title, style = MaterialTheme.typography.titleMedium)
                        Text("Repeat: " + repeatNames[task.repeat], style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}
