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
