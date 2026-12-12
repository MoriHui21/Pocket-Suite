# Pocket Suite chat 5: Planner calendar, habits and focus timer
$ErrorActionPreference = 'Stop'
if (-not (Test-Path 'app\src\main\java\com\pocketsuite\app\planner')) {
    Write-Host 'Wrong folder. Run this in your PocketSuite project folder.' -ForegroundColor Red
    exit 1
}
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Save($path, $text) {
    $full = Join-Path (Get-Location).Path $path
    [System.IO.File]::WriteAllText($full, $text.Replace("`r`n", "`n") + "`n", $utf8)
    Write-Host "Wrote $path"
}

Save 'app\src\main\java\com\pocketsuite\app\core\Search.kt' @'
package com.pocketsuite.app.core

import com.pocketsuite.app.planner.habitHits
import com.pocketsuite.app.planner.plannerHits

/** One search result: which mini-app it belongs to, and the text to show. */
class SearchHit(val appTitle: String, val text: String)

/**
 * Shared search. Every mini-app can add a provider to this list:
 * a function that takes what the user typed and returns matching hits.
 */
object SearchRegistry {
    val providers = mutableListOf<(String) -> List<SearchHit>>(::testItemHits, ::plannerHits, ::habitHits)

    fun search(query: String): List<SearchHit> = providers.flatMap { it(query) }
}

private fun testItemHits(query: String): List<SearchHit> {
    val item = SuiteStore.get("test.item")
    return if (item != null && item.contains(query, ignoreCase = true)) {
        listOf(SearchHit("Settings", "Test item: $item"))
    } else {
        emptyList()
    }
}
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\CalendarTab.kt' @'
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
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\FocusTab.kt' @'
package com.pocketsuite.app.planner

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.util.Locale
import kotlinx.coroutines.delay

@Composable
fun FocusTab(notificationsOn: Boolean, onStart: () -> Unit) {
    val context = LocalContext.current
    val version = FocusTimer.version
    val onBreak = remember(version) { FocusTimer.onBreak(context) }
    val end = remember(version) { FocusTimer.endsAt(context) }
    val paused = remember(version) { FocusTimer.pausedLeft(context) }
    val length = remember(version, onBreak) { FocusTimer.minutes(onBreak) }
    val doneToday = remember(version) { FocusTimer.doneToday() }
    var now by remember { mutableStateOf(System.currentTimeMillis()) }

    LaunchedEffect(end) {
        while (end > 0L) {
            now = System.currentTimeMillis()
            if (now >= end) {
                FocusTimer.fire(context)
                break
            }
            delay(250)
        }
    }

    val left = when {
        end > 0L -> (end - now).coerceIn(0L, 120 * 60_000L)
        paused > 0L -> paused
        else -> length * 60_000L
    }
    val seconds = (left + 999) / 1000

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (!notificationsOn) NotificationWarning()
        Text(if (onBreak) "Break" else "Focus", style = MaterialTheme.typography.titleLarge)
        Text(
            String.format(Locale.UK, "%d:%02d", seconds / 60, seconds % 60),
            style = MaterialTheme.typography.displayLarge,
            color = MaterialTheme.colorScheme.primary
        )
        LinearProgressIndicator(
            progress = { (left.toFloat() / (length * 60_000f)).coerceIn(0f, 1f) },
            modifier = Modifier.fillMaxWidth()
        )
        Button(
            onClick = {
                if (end > 0L) {
                    FocusTimer.pause(context)
                } else {
                    onStart()
                    now = System.currentTimeMillis()
                    FocusTimer.start(context)
                }
            },
            modifier = Modifier.fillMaxWidth()
        ) { Text(if (end > 0L) "Pause" else if (paused > 0L) "Resume" else "Start") }

        if (end > 0L || paused > 0L) {
            OutlinedButton(
                onClick = { FocusTimer.reset(context, onBreak) },
                modifier = Modifier.fillMaxWidth()
            ) { Text("Reset") }
        }
        OutlinedButton(
            onClick = { FocusTimer.reset(context, !onBreak) },
            modifier = Modifier.fillMaxWidth()
        ) { Text(if (onBreak) "Switch to focus" else "Switch to break") }

        if (end == 0L && paused == 0L) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedButton(onClick = { FocusTimer.setMinutes(onBreak, length - 1) }) {
                    Text("1 less")
                }
                Text("$length minutes", Modifier.padding(horizontal = 16.dp))
                OutlinedButton(onClick = { FocusTimer.setMinutes(onBreak, length + 1) }) {
                    Text("1 more")
                }
            }
        }
        Text("Focus sessions finished today: $doneToday")
    }
}
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\FocusTimer.kt' @'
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
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\HabitStore.kt' @'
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
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\HabitsTab.kt' @'
package com.pocketsuite.app.planner

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun HabitsTab() {
    val version = HabitStore.version
    val habits = remember(version) { HabitStore.load() }
    var editing by remember { mutableStateOf<Habit?>(null) }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item {
            Button(
                onClick = { editing = Habit(System.currentTimeMillis(), "") },
                modifier = Modifier.fillMaxWidth()
            ) { Text("Add habit") }
        }
        if (habits.isEmpty()) item { Text("No habits yet. Add one, then tap a day to tick it.") }
        items(habits, key = { it.id }) { habit ->
            HabitCard(habit, onClick = { editing = habit })
        }
    }

    val current = editing
    if (current != null) {
        HabitEditor(
            habit = current,
            isNew = habits.none { it.id == current.id },
            onClose = { editing = null }
        )
    }
}

@Composable
private fun HabitCard(habit: Habit, onClick: () -> Unit) {
    val count = streak(habit)
    Card(onClick = onClick) {
        Column(Modifier.fillMaxWidth().padding(12.dp)) {
            Text(habit.name, style = MaterialTheme.typography.titleMedium)
            Text(
                if (count == 1) "1 day in a row" else "$count days in a row",
                style = MaterialTheme.typography.bodySmall
            )
            Row(Modifier.padding(top = 8.dp)) {
                // The last seven days, oldest first, today on the right.
                for (back in 6 downTo 0) {
                    val time = middayFromToday(-back)
                    val key = dayKey(time)
                    val ticked = key in habit.days
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            SimpleDateFormat("EEE", Locale.UK).format(Date(time)),
                            style = MaterialTheme.typography.bodySmall
                        )
                        Box(
                            Modifier
                                .size(38.dp)
                                .clip(CircleShape)
                                .background(
                                    if (ticked) MaterialTheme.colorScheme.primary
                                    else MaterialTheme.colorScheme.surfaceVariant
                                )
                                .border(2.dp, MaterialTheme.colorScheme.primary, CircleShape)
                                .clickable {
                                    val days = if (ticked) habit.days - key else habit.days + key
                                    HabitStore.upsert(habit.copy(days = days))
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                SimpleDateFormat("d", Locale.UK).format(Date(time)),
                                color = if (ticked) MaterialTheme.colorScheme.onPrimary
                                else MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun HabitEditor(habit: Habit, isNew: Boolean, onClose: () -> Unit) {
    var name by remember { mutableStateOf(habit.name) }
    var confirmDelete by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(if (isNew) "New habit" else "Edit habit") },
        text = {
            Column {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("Habit name") },
                    modifier = Modifier.fillMaxWidth()
                )
                if (!isNew) {
                    TextButton(onClick = {
                        if (confirmDelete) {
                            HabitStore.delete(habit.id)
                            onClose()
                        } else {
                            confirmDelete = true
                        }
                    }) { Text(if (confirmDelete) "Tap again to delete" else "Delete habit") }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = name.isNotBlank(),
                onClick = {
                    HabitStore.upsert(habit.copy(name = name.trim()))
                    onClose()
                }
            ) { Text("Save") }
        },
        dismissButton = { TextButton(onClick = onClose) { Text("Cancel") } }
    )
}
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\PlannerScreen.kt' @'
package com.pocketsuite.app.planner

import android.Manifest
import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import java.util.Calendar

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlannerScreen() {
    val context = LocalContext.current
    val version = TaskStore.version
    val tasks = remember(version) { TaskStore.load() }
    var tab by rememberSaveable { mutableStateOf(0) }
    var editing by remember { mutableStateOf<Task?>(null) }
    var newDue by remember { mutableStateOf(0L) }
    var permissionChecks by remember { mutableStateOf(0) }
    val notificationsOn = remember(permissionChecks, version, tab) {
        NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { permissionChecks++ }

    fun askForNotifications() {
        if (!notificationsOn && Build.VERSION.SDK_INT >= 33) {
            permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    fun add(due: Long) {
        newDue = due
        editing = Task(id = System.currentTimeMillis(), title = "")
    }

    Column(Modifier.fillMaxSize()) {
        PrimaryTabRow(selectedTabIndex = tab) {
            listOf("Tasks", "Calendar", "Habits", "Focus").forEachIndexed { i, name ->
                Tab(selected = tab == i, onClick = { tab = i }, text = { Text(name) })
            }
        }
        when (tab) {
            0 -> TasksTab(tasks, notificationsOn, onAdd = { add(0L) }, onEdit = { editing = it })
            1 -> CalendarTab(tasks, onAdd = { add(it) }, onEdit = { editing = it })
            2 -> HabitsTab()
            else -> FocusTab(notificationsOn, onStart = { askForNotifications() })
        }
    }

    val current = editing
    if (current != null) {
        TaskEditor(
            task = current,
            isNew = tasks.none { it.id == current.id },
            initialDue = newDue,
            onCancel = { editing = null },
            onSave = { saved ->
                editing = null
                Reminders.cancel(context, saved.id)
                TaskStore.upsert(saved)
                Reminders.schedule(context, saved)
                if (saved.remindAt > 0L) askForNotifications()
            },
            onDelete = {
                editing = null
                Reminders.cancel(context, current.id)
                TaskStore.delete(current.id)
            }
        )
    }
}

fun setTaskDone(context: Context, task: Task, isDone: Boolean) {
    val now = System.currentTimeMillis()
    val updated = if (isDone && task.repeat != REPEAT_NONE) {
        // A repeating task moves on to its next date instead of finishing.
        val next = nextOccurrence(task.start, task.repeat, maxOf(now, task.due))
        task.copy(due = next, remindAt = next)
    } else if (isDone) {
        task.copy(done = true, remindAt = 0L)
    } else {
        task.copy(done = false, remindAt = if (task.due > now) task.due else 0L)
    }
    Reminders.cancel(context, task.id)
    TaskStore.upsert(updated)
    Reminders.schedule(context, updated)
}

@Composable
fun NotificationWarning() {
    val context = LocalContext.current
    Card {
        Column(Modifier.fillMaxWidth().padding(14.dp)) {
            Text("Notifications are off, so reminders cannot appear.")
            TextButton(onClick = { openNotificationSettings(context) }) {
                Text("Open notification settings")
            }
        }
    }
}

@Composable
private fun TasksTab(
    tasks: List<Task>,
    notificationsOn: Boolean,
    onAdd: () -> Unit,
    onEdit: (Task) -> Unit
) {
    val context = LocalContext.current
    val open = tasks.filter { !it.done }.sortedBy { if (it.due == 0L) Long.MAX_VALUE else it.due }
    val done = tasks.filter { it.done }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item {
            Button(onClick = onAdd, modifier = Modifier.fillMaxWidth()) { Text("Add task") }
        }
        if (!notificationsOn) item { NotificationWarning() }
        if (tasks.isEmpty()) item { Text("No tasks yet.") }
        items(open, key = { it.id }) { task ->
            TaskRow(task, onToggle = { setTaskDone(context, task, it) }, onClick = { onEdit(task) })
        }
        if (done.isNotEmpty()) {
            item { Text("Done", style = MaterialTheme.typography.titleMedium) }
            items(done, key = { it.id }) { task ->
                TaskRow(task, onToggle = { setTaskDone(context, task, it) }, onClick = { onEdit(task) })
            }
        }
    }
}

@Composable
fun TaskRow(task: Task, onToggle: (Boolean) -> Unit, onClick: () -> Unit) {
    Card(onClick = onClick) {
        Row(
            Modifier.fillMaxWidth().padding(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Checkbox(checked = task.done, onCheckedChange = onToggle)
            Column(Modifier.weight(1f).padding(start = 4.dp)) {
                Text(task.title, style = MaterialTheme.typography.titleMedium)
                if (task.due > 0L) {
                    val overdue = !task.done && task.due < System.currentTimeMillis()
                    Text(
                        (if (overdue) "Overdue: " else "") + formatWhen(task.due),
                        color = if (overdue) MaterialTheme.colorScheme.error
                        else MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall
                    )
                }
                if (task.repeat != REPEAT_NONE) {
                    Text(repeatNames[task.repeat], style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

@Composable
private fun TaskEditor(
    task: Task,
    isNew: Boolean,
    initialDue: Long,
    onCancel: () -> Unit,
    onSave: (Task) -> Unit,
    onDelete: () -> Unit
) {
    val context = LocalContext.current
    var title by remember { mutableStateOf(task.title) }
    var due by remember { mutableStateOf(if (isNew) initialDue else task.due) }
    var repeat by remember { mutableStateOf(task.repeat) }
    var confirmDelete by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text(if (isNew) "New task" else "Edit task") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = { Text("What needs doing?") },
                    modifier = Modifier.fillMaxWidth()
                )
                Spacer(Modifier.height(8.dp))
                OutlinedButton(
                    onClick = { pickWhen(context, due) { due = it } },
                    modifier = Modifier.fillMaxWidth()
                ) { Text(if (due > 0L) formatWhen(due) else "Set a reminder") }
                if (due > 0L) {
                    TextButton(onClick = { due = 0L; repeat = REPEAT_NONE }) {
                        Text("Remove reminder")
                    }
                    repeatNames.forEachIndexed { i, name ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            RadioButton(selected = repeat == i, onClick = { repeat = i })
                            Text(name)
                        }
                    }
                    if (repeat == REPEAT_NONE && due < System.currentTimeMillis()) {
                        Text("That time has passed, so there will be no notification.")
                    }
                }
                if (!isNew) {
                    TextButton(onClick = { if (confirmDelete) onDelete() else confirmDelete = true }) {
                        Text(if (confirmDelete) "Tap again to delete" else "Delete task")
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = title.isNotBlank(),
                onClick = {
                    val now = System.currentTimeMillis()
                    val saved = if (due == task.due && repeat == task.repeat) {
                        task.copy(title = title.trim())
                    } else {
                        val shown = if (repeat != REPEAT_NONE && due <= now) {
                            nextOccurrence(due, repeat, now)
                        } else {
                            due
                        }
                        task.copy(
                            title = title.trim(),
                            start = due,
                            due = shown,
                            remindAt = if (shown > now) shown else 0L,
                            repeat = repeat,
                            done = false
                        )
                    }
                    onSave(saved)
                }
            ) { Text("Save") }
        },
        dismissButton = { TextButton(onClick = onCancel) { Text("Cancel") } }
    )
}

/** Asks for a date, then a time. */
private fun pickWhen(context: Context, current: Long, onPicked: (Long) -> Unit) {
    val c = Calendar.getInstance()
    if (current > 0L) c.timeInMillis = current else c.add(Calendar.HOUR_OF_DAY, 1)
    DatePickerDialog(
        context,
        { _, year, month, day ->
            TimePickerDialog(
                context,
                { _, hour, minute ->
                    val picked = Calendar.getInstance()
                    picked.set(year, month, day, hour, minute, 0)
                    picked.set(Calendar.MILLISECOND, 0)
                    onPicked(picked.timeInMillis)
                },
                c.get(Calendar.HOUR_OF_DAY),
                c.get(Calendar.MINUTE),
                true
            ).show()
        },
        c.get(Calendar.YEAR),
        c.get(Calendar.MONTH),
        c.get(Calendar.DAY_OF_MONTH)
    ).show()
}

private fun openNotificationSettings(context: Context) {
    val intent = if (Build.VERSION.SDK_INT >= 26) {
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
    } else {
        Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:" + context.packageName)
        )
    }
    context.startActivity(intent)
}
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\ReminderReceiver.kt' @'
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
'@

Save 'app\src\main\java\com\pocketsuite\app\planner\Reminders.kt' @'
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
'@

Write-Host 'Done. All files written.' -ForegroundColor Green
