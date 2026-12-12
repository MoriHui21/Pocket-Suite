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
