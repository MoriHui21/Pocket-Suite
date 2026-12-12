# Stage 4: Planner tasks and reminders
$ErrorActionPreference = "Stop"
$root = (Get-Location).Path
$main = Join-Path $root "app\src\main\java\com\pocketsuite\app\MainActivity.kt"
if (-not (Test-Path $main)) { Write-Host "Wrong folder. Run this inside your PocketSuite project folder." -ForegroundColor Red; exit 1 }
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Save-File($path, $text) {
    $full = Join-Path $root $path
    New-Item -ItemType Directory -Force -Path (Split-Path $full) | Out-Null
    [System.IO.File]::WriteAllText($full, $text.Replace("`r`n", "`n") + "`n", $utf8)
    Write-Host "Wrote $path"
}

Save-File 'app\src\main\java\com\pocketsuite\app\planner\TaskStore.kt' @'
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
'@

Save-File 'app\src\main\java\com\pocketsuite\app\planner\Reminders.kt' @'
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

Save-File 'app\src\main\java\com\pocketsuite\app\planner\ReminderReceiver.kt' @'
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
        } else {
            Reminders.rescheduleAll(context)
        }
    }
}
'@

Save-File 'app\src\main\java\com\pocketsuite\app\planner\PlannerScreen.kt' @'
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import java.util.Calendar

@Composable
fun PlannerScreen() {
    val context = LocalContext.current
    val version = TaskStore.version
    val tasks = remember(version) { TaskStore.load() }
    var editing by remember { mutableStateOf<Task?>(null) }
    var permissionChecks by remember { mutableStateOf(0) }
    val notificationsOn = remember(permissionChecks, version) {
        NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { permissionChecks++ }

    fun askForNotifications() {
        if (Build.VERSION.SDK_INT >= 33) {
            permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    val open = tasks.filter { !it.done }.sortedBy { if (it.due == 0L) Long.MAX_VALUE else it.due }
    val done = tasks.filter { it.done }

    fun setDone(task: Task, isDone: Boolean) {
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

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item {
            Button(
                onClick = { editing = Task(id = System.currentTimeMillis(), title = "") },
                modifier = Modifier.fillMaxWidth()
            ) { Text("Add task") }
        }
        if (!notificationsOn) {
            item {
                Card {
                    Column(Modifier.fillMaxWidth().padding(14.dp)) {
                        Text("Notifications are off, so reminders cannot appear.")
                        TextButton(onClick = { openNotificationSettings(context) }) {
                            Text("Open notification settings")
                        }
                    }
                }
            }
        }
        if (tasks.isEmpty()) item { Text("No tasks yet.") }
        items(open, key = { it.id }) { task ->
            TaskRow(task, onToggle = { setDone(task, it) }, onClick = { editing = task })
        }
        if (done.isNotEmpty()) {
            item { Text("Done", style = MaterialTheme.typography.titleMedium) }
            items(done, key = { it.id }) { task ->
                TaskRow(task, onToggle = { setDone(task, it) }, onClick = { editing = task })
            }
        }
    }

    val current = editing
    if (current != null) {
        TaskEditor(
            task = current,
            isNew = tasks.none { it.id == current.id },
            onCancel = { editing = null },
            onSave = { saved ->
                editing = null
                Reminders.cancel(context, saved.id)
                TaskStore.upsert(saved)
                Reminders.schedule(context, saved)
                if (saved.remindAt > 0L && !notificationsOn) askForNotifications()
            },
            onDelete = {
                editing = null
                Reminders.cancel(context, current.id)
                TaskStore.delete(current.id)
            }
        )
    }
}

@Composable
private fun TaskRow(task: Task, onToggle: (Boolean) -> Unit, onClick: () -> Unit) {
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
    onCancel: () -> Unit,
    onSave: (Task) -> Unit,
    onDelete: () -> Unit
) {
    val context = LocalContext.current
    var title by remember { mutableStateOf(task.title) }
    var due by remember { mutableStateOf(task.due) }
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

Save-File 'app\src\main\res\drawable\ic_reminder.xml' @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M12,2 A10,10 0 1,0 12,22 A10,10 0 1,0 12,2 Z M11,6 L13,6 L13,11.6 L16.5,13.7 L15.5,15.4 L11,12.7 Z" />
</vector>
'@

Save-File 'app\src\main\java\com\pocketsuite\app\core\Search.kt' @'
package com.pocketsuite.app.core

import com.pocketsuite.app.planner.plannerHits

/** One search result: which mini-app it belongs to, and the text to show. */
class SearchHit(val appTitle: String, val text: String)

/**
 * Shared search. Every mini-app can add a provider to this list:
 * a function that takes what the user typed and returns matching hits.
 */
object SearchRegistry {
    val providers = mutableListOf<(String) -> List<SearchHit>>(::testItemHits, ::plannerHits)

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

Save-File 'app\src\main\AndroidManifest.xml' @'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">

    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
    <uses-permission android:name="android.permission.USE_EXACT_ALARM" />
    <uses-permission
        android:name="android.permission.SCHEDULE_EXACT_ALARM"
        android:maxSdkVersion="32" />

    <application
        android:allowBackup="true"
        android:dataExtractionRules="@xml/data_extraction_rules"
        android:fullBackupContent="@xml/backup_rules"
        android:icon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:roundIcon="@mipmap/ic_launcher_round"
        android:supportsRtl="true"
        android:theme="@style/Theme.PocketSuite">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:label="@string/app_name"
            android:theme="@style/Theme.PocketSuite"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />

                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <receiver
            android:name=".planner.ReminderReceiver"
            android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
                <action android:name="android.intent.action.TIME_SET" />
                <action android:name="android.intent.action.TIMEZONE_CHANGED" />
                <action android:name="android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" />
            </intent-filter>
        </receiver>
    </application>

</manifest>
'@

$code = [System.IO.File]::ReadAllText($main)
if (-not $code.Contains("Reminders.rescheduleAll")) {
    $old = "SuiteStore.init(this)"
    if (-not $code.Contains($old)) { Write-Host "Could not update MainActivity.kt. Tell Claude." -ForegroundColor Red; exit 1 }
    $code = $code.Replace($old, $old + "`n        com.pocketsuite.app.planner.Reminders.rescheduleAll(this)")
    [System.IO.File]::WriteAllText($main, $code, $utf8)
    Write-Host "Updated MainActivity.kt"
}
Write-Host "Stage 4 files are in place." -ForegroundColor Green
