# Pocket Suite - chat 3: backup, restore, app lock, shared search
# Run this in your project folder (the one that contains gradlew.bat).

$ErrorActionPreference = "Stop"
$base = "app\src\main\java\com\pocketsuite\app"

if (-not (Test-Path "$base\MainActivity.kt")) {
    Write-Host "Cannot find $base\MainActivity.kt" -ForegroundColor Red
    Write-Host "Make sure PowerShell is open in your Pocket-Suite project folder, then try again."
    exit 1
}

function Write-Utf8($relativePath, $text) {
    $full = Join-Path (Get-Location).Path $relativePath
    $dir = Split-Path $full
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    [System.IO.File]::WriteAllText($full, $text, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "Wrote $relativePath"
}

# ---------------------------------------------------------------- SuiteStore.kt
$t = @'
package com.pocketsuite.app.core

import android.content.Context
import android.content.SharedPreferences

/**
 * The one shared place where mini-apps keep their data.
 * Each value is a text string (later chats store JSON text in it).
 * Keys look like "planner.tasks" or "test.item".
 * Everything in here is included in backups.
 */
object SuiteStore {
    private var prefs: SharedPreferences? = null

    fun init(context: Context) {
        if (prefs == null) {
            prefs = context.applicationContext.getSharedPreferences("suite_data", Context.MODE_PRIVATE)
        }
    }

    private fun p(): SharedPreferences = prefs ?: error("SuiteStore.init was not called")

    fun get(key: String): String? = p().getString(key, null)

    fun put(key: String, value: String) {
        p().edit().putString(key, value).apply()
    }

    fun remove(key: String) {
        p().edit().remove(key).apply()
    }

    fun all(): Map<String, String> {
        val out = HashMap<String, String>()
        for ((k, v) in p().all) {
            if (v is String) out[k] = v
        }
        return out
    }

    /** Throws away everything and stores exactly this map (used by restore). */
    fun replaceAll(map: Map<String, String>) {
        val e = p().edit()
        e.clear()
        for ((k, v) in map) e.putString(k, v)
        e.commit()
    }
}
'@
Write-Utf8 "$base\core\SuiteStore.kt" $t

# ---------------------------------------------------------------- AppLock.kt
$t = @'
package com.pocketsuite.app.core

import android.app.KeyguardManager
import android.content.Context

/** Remembers whether the app lock is on. The lock itself uses the phone's own screen lock. */
object AppLock {
    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences("settings", Context.MODE_PRIVATE).getBoolean("lock", false)

    fun setEnabled(context: Context, on: Boolean) {
        context.getSharedPreferences("settings", Context.MODE_PRIVATE)
            .edit().putBoolean("lock", on).apply()
    }

    fun phoneHasScreenLock(context: Context): Boolean {
        val km = context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        return km.isDeviceSecure
    }
}
'@
Write-Utf8 "$base\core\AppLock.kt" $t

# ---------------------------------------------------------------- Backup.kt
$t = @'
package com.pocketsuite.app.core

import android.content.Context
import org.json.JSONObject

/** Turns all app data into one text file, and puts it back again. */
object Backup {
    private const val APP = "PocketSuite"
    private const val VERSION = 1

    fun build(context: Context): String {
        val root = JSONObject()
        root.put("app", APP)
        root.put("version", VERSION)
        root.put("created", System.currentTimeMillis())

        val settings = JSONObject()
        val sp = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        if (sp.contains("dark")) settings.put("dark", sp.getBoolean("dark", false))
        root.put("settings", settings)

        val data = JSONObject()
        for ((k, v) in SuiteStore.all()) data.put(k, v)
        root.put("data", data)

        return root.toString(2)
    }

    /** Returns null when it worked, or a plain-language error message. */
    fun restore(context: Context, text: String): String? {
        val root = try {
            JSONObject(text)
        } catch (e: Exception) {
            return "That file is not a Pocket Suite backup."
        }
        if (root.optString("app") != APP) return "That file is not a Pocket Suite backup."
        if (root.optInt("version", 0) > VERSION) return "This backup was made by a newer version of the app."
        val data = root.optJSONObject("data") ?: return "The backup file has no data in it."

        val map = HashMap<String, String>()
        val keys = data.keys()
        while (keys.hasNext()) {
            val k = keys.next()
            map[k] = data.getString(k)
        }
        SuiteStore.replaceAll(map)

        val settings = root.optJSONObject("settings")
        if (settings != null && settings.has("dark")) {
            context.getSharedPreferences("settings", Context.MODE_PRIVATE)
                .edit().putBoolean("dark", settings.getBoolean("dark")).apply()
        }
        return null
    }
}
'@
Write-Utf8 "$base\core\Backup.kt" $t

# ---------------------------------------------------------------- Search.kt
$t = @'
package com.pocketsuite.app.core

/** One search result: which mini-app it belongs to, and the text to show. */
class SearchHit(val appTitle: String, val text: String)

/**
 * Shared search. Every mini-app can add a provider to this list:
 * a function that takes what the user typed and returns matching hits.
 */
object SearchRegistry {
    val providers = mutableListOf<(String) -> List<SearchHit>>(::testItemHits)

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
Write-Utf8 "$base\core\Search.kt" $t

# ---------------------------------------------------------------- SettingsScreen.kt
$t = @'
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
'@
Write-Utf8 "$base\core\SettingsScreen.kt" $t

# ---------------------------------------------------------------- MainActivity.kt
$t = @'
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
'@
Write-Utf8 "$base\MainActivity.kt" $t

Write-Host ""
Write-Host "Done. 6 files written." -ForegroundColor Green
Write-Host "Next: git add ., then git commit, then git push."
