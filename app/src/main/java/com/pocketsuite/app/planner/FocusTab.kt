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
