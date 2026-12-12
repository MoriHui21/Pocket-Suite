package com.pocketsuite.app.core

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun SettingsScreen(
    lockEnabled: Boolean,
    onLockChange: (Boolean) -> Unit,
    onRestored: () -> Unit
) {
    val context = LocalContext.current
    var status by remember { mutableStateOf("") }
    var lockMessage by remember { mutableStateOf("") }
    var testItem by remember { mutableStateOf(SuiteStore.get("test.item") ?: "") }
    var pendingRestore by remember { mutableStateOf<Uri?>(null) }

    val saveLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        if (uri != null) {
            status = try {
                context.contentResolver.openOutputStream(uri, "wt")?.use {
                    it.write(Backup.build(context).toByteArray(Charsets.UTF_8))
                }
                "Backup saved."
            } catch (e: Exception) {
                "Could not save the backup: " + (e.message ?: "unknown error")
            }
        }
    }

    val openLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) pendingRestore = uri
    }

    val uriToRestore = pendingRestore
    if (uriToRestore != null) {
        AlertDialog(
            onDismissRequest = { pendingRestore = null },
            title = { Text("Restore this backup?") },
            text = { Text("This replaces everything in Pocket Suite with what is in the backup file.") },
            confirmButton = {
                TextButton(onClick = {
                    pendingRestore = null
                    val result = try {
                        val text = context.contentResolver.openInputStream(uriToRestore)
                            ?.use { it.readBytes().toString(Charsets.UTF_8) }
                        if (text == null) "Could not open that file." else Backup.restore(context, text)
                    } catch (e: Exception) {
                        "Could not read that file."
                    }
                    if (result == null) onRestored() else status = result
                }) { Text("Restore") }
            },
            dismissButton = {
                TextButton(onClick = { pendingRestore = null }) { Text("Cancel") }
            }
        )
    }

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("Test item", style = MaterialTheme.typography.titleMedium)
        Text("Type anything here. It is saved on the phone and included in backups. We use it to check that restore works.")
        OutlinedTextField(
            value = testItem,
            onValueChange = {
                testItem = it
                SuiteStore.put("test.item", it)
            },
            label = { Text("Test item") },
            modifier = Modifier.fillMaxWidth()
        )

        HorizontalDivider()

        Text("Backup", style = MaterialTheme.typography.titleMedium)
        Text("A backup is one file holding all your data. Keep a copy somewhere safe, such as Google Drive or your PC.")
        Button(
            onClick = {
                val day = SimpleDateFormat("yyyy-MM-dd", Locale.UK).format(Date())
                saveLauncher.launch("pocket-suite-backup-$day.json")
            },
            modifier = Modifier.fillMaxWidth()
        ) { Text("Make a backup file") }
        OutlinedButton(
            onClick = { openLauncher.launch(arrayOf("*/*")) },
            modifier = Modifier.fillMaxWidth()
        ) { Text("Restore from a backup file") }
        if (status.isNotEmpty()) Text(status)

        HorizontalDivider()

        Text("Security", style = MaterialTheme.typography.titleMedium)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("Lock the app")
                Text(
                    "Asks for your phone's PIN, pattern or fingerprint when you come back to the app.",
                    style = MaterialTheme.typography.bodySmall
                )
            }
            Switch(
                checked = lockEnabled,
                onCheckedChange = { on ->
                    if (on && !AppLock.phoneHasScreenLock(context)) {
                        lockMessage = "Set a screen lock in your phone's Settings first."
                    } else {
                        lockMessage = ""
                        onLockChange(on)
                    }
                }
            )
        }
        if (lockMessage.isNotEmpty()) Text(lockMessage)
    }
}