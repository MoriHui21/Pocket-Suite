package com.pocketsuite.app.notes

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

@Composable
fun NotesScreen() {
    var openId by rememberSaveable { mutableStateOf(-1L) }
    var query by rememberSaveable { mutableStateOf("") }
    var folder by rememberSaveable { mutableStateOf("") }
    var tag by rememberSaveable { mutableStateOf("") }

    if (openId == -1L) {
        NoteList(
            query, { query = it },
            folder, { folder = it },
            tag, { tag = it },
            onOpen = { openId = it }
        )
    } else {
        NoteEditor(openId, folder, onClose = { openId = -1L })
    }
}

@Composable
private fun NoteList(
    query: String, onQuery: (String) -> Unit,
    folder: String, onFolder: (String) -> Unit,
    tag: String, onTag: (String) -> Unit,
    onOpen: (Long) -> Unit
) {
    val all = remember { NoteStore.load().sortedByDescending { it.updated } }
    val folders = all.map { it.folder.trim() }.filter { it.isNotEmpty() }.distinct().sorted()
    val tags = all.flatMap { it.tagList() }.distinct().sorted()
    val useFolder = if (folder in folders) folder else ""
    val useTag = if (tag in tags) tag else ""
    val shown = all.filter {
        (useFolder.isEmpty() || it.folder.trim() == useFolder) &&
            (useTag.isEmpty() || useTag in it.tagList()) &&
            (query.isBlank() || it.matches(query.trim()))
    }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = { onOpen(System.currentTimeMillis()) },
                    modifier = Modifier.weight(1f)
                ) { Text("New note") }
                OutlinedButton(
                    onClick = {
                        val id = System.currentTimeMillis()
                        onOpen(-id)
                    },
                    modifier = Modifier.weight(1f)
                ) { Text("New checklist") }
            }
        }
        item {
            OutlinedTextField(
                value = query,
                onValueChange = onQuery,
                label = { Text("Search notes") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
        }
        if (folders.isNotEmpty()) item { Chips("Folders", folders, useFolder, onFolder) }
        if (tags.isNotEmpty()) item { Chips("Tags", tags, useTag, onTag) }
        if (shown.isEmpty()) item { Text(if (all.isEmpty()) "No notes yet." else "Nothing found.") }
        items(shown, key = { it.id }) { note ->
            Card(onClick = { onOpen(note.id) }) {
                Column(Modifier.fillMaxWidth().padding(14.dp)) {
                    Text(note.title.ifBlank { "Untitled" }, style = MaterialTheme.typography.titleMedium)
                    val preview = if (note.checklist) {
                        "" + note.items.count { it.done } + " of " + note.items.size + " ticked"
                    } else {
                        note.body
                    }
                    if (preview.isNotBlank()) {
                        Text(preview, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    val labels = listOf(note.folder.trim()).filter { it.isNotEmpty() } +
                        note.tagList().map { "#$it" }
                    if (labels.isNotEmpty()) {
                        Text(
                            labels.joinToString("  "),
                            color = MaterialTheme.colorScheme.primary,
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                }
            }
        }
    }
}

/** A sideways-scrolling row of buttons. Tap the chosen one again to clear it. */
@Composable
private fun Chips(name: String, options: List<String>, chosen: String, onChoose: (String) -> Unit) {
    Column {
        Text(name, style = MaterialTheme.typography.bodySmall)
        Row(
            Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            options.forEach { option ->
                FilterChip(
                    selected = option == chosen,
                    onClick = { onChoose(if (option == chosen) "" else option) },
                    label = { Text(option) }
                )
            }
        }
    }
}

// A negative id means "new checklist". It is saved with the positive number.
@Composable
private fun NoteEditor(openId: Long, startFolder: String, onClose: () -> Unit) {
    val id = if (openId < 0) -openId else openId
    var note by remember(openId) {
        mutableStateOf(
            NoteStore.load().find { it.id == id }
                ?: Note(id = id, checklist = openId < 0, folder = startFolder)
        )
    }
    val folders = remember {
        NoteStore.load().map { it.folder.trim() }.filter { it.isNotEmpty() }.distinct().sorted()
    }
    var newItem by rememberSaveable { mutableStateOf("") }
    var askDelete by remember { mutableStateOf(false) }

    fun change(changed: Note) {
        note = changed
        NoteStore.save(changed)
    }

    fun addItem() {
        if (newItem.isNotBlank()) {
            change(note.copy(items = note.items + CheckItem(System.currentTimeMillis(), newItem.trim(), false)))
            newItem = ""
        }
    }

    fun close() {
        addItem()
        onClose()
    }

    BackHandler { close() }

    if (askDelete) {
        AlertDialog(
            onDismissRequest = { askDelete = false },
            title = { Text("Delete this note?") },
            text = { Text("This cannot be undone.") },
            confirmButton = {
                TextButton(onClick = {
                    askDelete = false
                    NoteStore.delete(id)
                    onClose()
                }) { Text("Delete") }
            },
            dismissButton = {
                TextButton(onClick = { askDelete = false }) { Text("Cancel") }
            }
        )
    }

    LazyColumn(
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize().imePadding()
    ) {
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { close() }) { Text("Done") }
                OutlinedButton(onClick = { change(note.switchType()) }) {
                    Text(if (note.checklist) "Make text" else "Make checklist")
                }
                TextButton(onClick = { askDelete = true }) { Text("Delete") }
            }
        }
        item {
            OutlinedTextField(
                value = note.title,
                onValueChange = { change(note.copy(title = it)) },
                label = { Text("Title") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
        }
        if (note.checklist) {
            items(note.items, key = { it.id }) { item ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(
                        checked = item.done,
                        onCheckedChange = { done ->
                            change(note.copy(items = note.items.map {
                                if (it.id == item.id) it.copy(done = done) else it
                            }))
                        }
                    )
                    OutlinedTextField(
                        value = item.text,
                        onValueChange = { text ->
                            change(note.copy(items = note.items.map {
                                if (it.id == item.id) it.copy(text = text) else it
                            }))
                        },
                        textStyle = MaterialTheme.typography.bodyLarge.copy(
                            textDecoration = if (item.done) TextDecoration.LineThrough else TextDecoration.None,
                            color = MaterialTheme.colorScheme.onBackground
                        ),
                        modifier = Modifier.weight(1f)
                    )
                    TextButton(onClick = {
                        change(note.copy(items = note.items.filter { it.id != item.id }))
                    }) { Text("X") }
                }
            }
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = newItem,
                        onValueChange = { newItem = it },
                        label = { Text("New item") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { addItem() }),
                        modifier = Modifier.weight(1f)
                    )
                    TextButton(onClick = { addItem() }) { Text("Add") }
                }
            }
        } else {
            item {
                OutlinedTextField(
                    value = note.body,
                    onValueChange = { change(note.copy(body = it)) },
                    label = { Text("Note") },
                    minLines = 8,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }
        item {
            OutlinedTextField(
                value = note.folder,
                onValueChange = { change(note.copy(folder = it)) },
                label = { Text("Folder (optional)") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
        }
        if (folders.isNotEmpty()) {
            item { Chips("Pick a folder", folders, note.folder.trim()) { change(note.copy(folder = it)) } }
        }
        item {
            OutlinedTextField(
                value = note.tags,
                onValueChange = { change(note.copy(tags = it)) },
                label = { Text("Tags, separated by commas") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
        }
    }
}