package com.pocketsuite.app

import android.app.KeyguardManager
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.SystemClock
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.pocketsuite.app.core.AppLock
import com.pocketsuite.app.core.SearchRegistry
import com.pocketsuite.app.core.SettingsScreen
import com.pocketsuite.app.core.SuiteStore
import com.pocketsuite.app.ui.SuiteTheme

class MainActivity : ComponentActivity() {
    private var locked by mutableStateOf(false)
    private var authenticating = false
    private var stoppedAt = 0L
    private lateinit var authLauncher: ActivityResultLauncher<Intent>

    companion object {
        // Lives as long as the app process. If the system kills the app, this resets and the lock asks again.
        private var unlockedInProcess = false
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        SuiteStore.init(this)
        com.pocketsuite.app.planner.Reminders.rescheduleAll(this)
        val prefs = getSharedPreferences("settings", MODE_PRIVATE)

        authLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            authenticating = false
            if (result.resultCode == RESULT_OK) {
                unlockedInProcess = true
                locked = false
            }
        }
        locked = AppLock.isEnabled(this) && !unlockedInProcess

        setContent {
            val systemDark = isSystemInDarkTheme()
            var dark by remember {
                mutableStateOf(prefs.getBoolean("dark", systemDark))
            }
            var lockEnabled by remember { mutableStateOf(AppLock.isEnabled(this@MainActivity)) }
            LaunchedEffect(dark) {
                val bars = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT) { dark }
                enableEdgeToEdge(bars, bars)
            }
            SuiteTheme(dark) {
                if (locked) {
                    LockedScreen(onUnlock = { startUnlock() })
                } else {
                    Suite(
                        dark = dark,
                        lockEnabled = lockEnabled,
                        toggleDark = {
                            dark = !dark
                            prefs.edit().putBoolean("dark", dark).apply()
                        },
                        onLockChange = { on ->
                            AppLock.setEnabled(this@MainActivity, on)
                            lockEnabled = on
                            if (on) unlockedInProcess = true
                        },
                        onRestored = {
                            Toast.makeText(this@MainActivity, "Backup restored", Toast.LENGTH_LONG).show()
                            recreate()
                        }
                    )
                }
            }
        }
    }

    override fun onStop() {
        super.onStop()
        stoppedAt = SystemClock.elapsedRealtime()
    }

    override fun onStart() {
        super.onStart()
        val awayLongEnough = SystemClock.elapsedRealtime() - stoppedAt > 10_000
        if (stoppedAt > 0 && !authenticating && AppLock.isEnabled(this) && awayLongEnough) {
            unlockedInProcess = false
            locked = true
        }
    }

    private fun startUnlock() {
        if (authenticating) return
        val km = getSystemService(KEYGUARD_SERVICE) as KeyguardManager
        val intent = km.createConfirmDeviceCredentialIntent("Pocket Suite", "Unlock to continue")
        if (intent == null) {
            // The phone has no screen lock any more, so there is nothing to ask for.
            unlockedInProcess = true
            locked = false
            return
        }
        authenticating = true
        authLauncher.launch(intent)
    }
}

@Composable
private fun LockedScreen(onUnlock: () -> Unit) {
    LaunchedEffect(Unit) { onUnlock() }
    Scaffold { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().padding(24.dp),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text("Pocket Suite is locked", style = MaterialTheme.typography.headlineSmall)
            Spacer(Modifier.height(16.dp))
            Button(onClick = onUnlock) { Text("Unlock") }
        }
    }
}

// open: -1 = home screen, -2 = Settings, 0 or more = a mini-app
@Composable
private fun Suite(
    dark: Boolean,
    lockEnabled: Boolean,
    toggleDark: () -> Unit,
    onLockChange: (Boolean) -> Unit,
    onRestored: () -> Unit
) {
    var open by rememberSaveable { mutableStateOf(-1) }
    var query by rememberSaveable { mutableStateOf("") }
    BackHandler(enabled = open != -1) { open = -1 }

    Scaffold { padding ->
        Column(Modifier.padding(padding).fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().padding(16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (open != -1) TextButton(onClick = { open = -1 }) { Text("Back") }
                Text(
                    when {
                        open == -2 -> "Settings"
                        open >= 0 -> miniApps[open].title
                        else -> "Pocket Suite"
                    },
                    Modifier.weight(1f),
                    style = MaterialTheme.typography.headlineSmall
                )
                if (open == -1) {
                    TextButton(onClick = { open = -2 }) { Text("Settings") }
                    TextButton(onClick = toggleDark) {
                        Text(if (dark) "Light mode" else "Dark mode")
                    }
                }
            }

            when {
                open == -2 -> SettingsScreen(lockEnabled, onLockChange, onRestored)
                open >= 0 -> miniApps[open].screen()
                else -> {
                    OutlinedTextField(
                        value = query,
                        onValueChange = { query = it },
                        label = { Text("Search") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp)
                    )
                    val q = query.trim()
                    if (q.isEmpty()) {
                        LazyVerticalGrid(
                            columns = GridCells.Adaptive(150.dp),
                            contentPadding = PaddingValues(16.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            items(miniApps.size) { i ->
                                Card(onClick = { open = i }) {
                                    Column(Modifier.fillMaxWidth().heightIn(min = 104.dp).padding(14.dp)) {
                                        Text(
                                            miniApps[i].title,
                                            color = MaterialTheme.colorScheme.primary,
                                            style = MaterialTheme.typography.titleLarge
                                        )
                                        Text(miniApps[i].about, Modifier.padding(top = 6.dp))
                                    }
                                }
                            }
                        }
                    } else {
                        val appMatches = miniApps.indices.filter {
                            miniApps[it].title.contains(q, true) || miniApps[it].about.contains(q, true)
                        }
                        val hits = SearchRegistry.search(q)
                        LazyColumn(
                            contentPadding = PaddingValues(16.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(appMatches.size) { n ->
                                val i = appMatches[n]
                                Card(onClick = { open = i; query = "" }) {
                                    Column(Modifier.fillMaxWidth().padding(14.dp)) {
                                        Text(
                                            miniApps[i].title,
                                            color = MaterialTheme.colorScheme.primary,
                                            style = MaterialTheme.typography.titleMedium
                                        )
                                        Text(miniApps[i].about)
                                    }
                                }
                            }
                            items(hits.size) { n ->
                                val h = hits[n]
                                Card(onClick = {
                                    val i = miniApps.indexOfFirst { it.title == h.appTitle }
                                    open = if (i >= 0) i else -2
                                    query = ""
                                }) {
                                    Column(Modifier.fillMaxWidth().padding(14.dp)) {
                                        Text(
                                            h.appTitle,
                                            color = MaterialTheme.colorScheme.primary,
                                            style = MaterialTheme.typography.titleMedium
                                        )
                                        Text(h.text)
                                    }
                                }
                            }
                            if (appMatches.isEmpty() && hits.isEmpty()) {
                                item { Text("Nothing found.") }
                            }
                        }
                    }
                }
            }
        }
    }
}