# Pocket Suite, chat 2: home screen, 12 tiles, dark mode
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$src = Join-Path $root 'app\src\main\java\com\pocketsuite\app'
$main = Join-Path $src 'MainActivity.kt'
if (-not (Test-Path $main)) {
    Write-Host 'STOP: put apply_02.ps1 in your project folder (the one with the "app" folder in it).' -ForegroundColor Red
    exit 1
}
$backup = Join-Path $root 'MainActivity.before02.txt'
if (-not (Test-Path $backup)) { Copy-Item $main $backup }

function Save($relative, $text) {
    $path = Join-Path $src $relative
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text)
}

# One folder and one placeholder screen per mini-app: folder, class name, title, description
$apps = @(
    @('planner','Planner','Planner','Tasks and habits'),
    @('notes','Notes','Notes','Lists and ideas'),
    @('money','Money','Money','Budget envelopes'),
    @('food','Food','Food','Food diary'),
    @('scanscore','ScanScore','Scan & Score','Check a barcode'),
    @('sleep','Sleep','Sleep','Alarm and sleep log'),
    @('scanner','Scanner','Scanner','Paper to PDF'),
    @('files','Files','Files','Browse and move'),
    @('photo','Photo','Photo','Crop and adjust'),
    @('walks','Walks','Walks','Record a route'),
    @('routines','Routines','Routines','When this, do that'),
    @('vault','Vault','Vault','Passwords')
)

$screen = @'
package com.pocketsuite.app.FOLDER

import androidx.compose.runtime.Composable
import com.pocketsuite.app.ui.Placeholder

@Composable
fun NAMEScreen() {
    Placeholder("DESC")
}
'@

foreach ($a in $apps) {
    $code = $screen.Replace('FOLDER', $a[0]).Replace('NAME', $a[1]).Replace('DESC', $a[3])
    Save "$($a[0])\$($a[1])Screen.kt" $code
}

$imports = ($apps | ForEach-Object { "import com.pocketsuite.app.$($_[0]).$($_[1])Screen" }) -join "`n"
$entries = ($apps | ForEach-Object { "    MiniApp(`"$($_[2])`", `"$($_[3])`") { $($_[1])Screen() }," }) -join "`n"

$list = @'
package com.pocketsuite.app

import androidx.compose.runtime.Composable
IMPORTS

class MiniApp(val title: String, val about: String, val screen: @Composable () -> Unit)

val miniApps = listOf(
ENTRIES
)
'@
Save 'MiniApps.kt' $list.Replace('IMPORTS', $imports).Replace('ENTRIES', $entries)

Save 'ui\Placeholder.kt' @'
package com.pocketsuite.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

@Composable
fun Placeholder(about: String) {
    Column(Modifier.padding(20.dp)) {
        Text(about, style = MaterialTheme.typography.titleMedium)
        Text("Not built yet.", Modifier.padding(top = 8.dp))
    }
}
'@

Save 'ui\Theme.kt' @'
package com.pocketsuite.app.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val Light = lightColorScheme(
    primary = Color(0xFF2F5D8A),
    background = Color(0xFFEEF1F4),
    onBackground = Color(0xFF17222E),
    surfaceVariant = Color(0xFFFFFFFF),
    onSurfaceVariant = Color(0xFF17222E)
)

private val Dark = darkColorScheme(
    primary = Color(0xFF8FB8E0),
    background = Color(0xFF10171F),
    onBackground = Color(0xFFE4EAF0),
    surfaceVariant = Color(0xFF1F2C39),
    onSurfaceVariant = Color(0xFFE4EAF0)
)

@Composable
fun SuiteTheme(dark: Boolean, content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (dark) Dark else Light, content = content)
}
'@

Save 'MainActivity.kt' @'
package com.pocketsuite.app

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.pocketsuite.app.ui.SuiteTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val prefs = getSharedPreferences("settings", MODE_PRIVATE)
        setContent {
            val systemDark = isSystemInDarkTheme()
            var dark by remember {
                mutableStateOf(prefs.getBoolean("dark", systemDark))
            }
            LaunchedEffect(dark) {
                val bars = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT) { dark }
                enableEdgeToEdge(bars, bars)
            }
            SuiteTheme(dark) {
                Suite(dark) {
                    dark = !dark
                    prefs.edit().putBoolean("dark", dark).apply()
                }
            }
        }
    }
}

@Composable
private fun Suite(dark: Boolean, toggleDark: () -> Unit) {
    var open by rememberSaveable { mutableStateOf(-1) }
    BackHandler(enabled = open >= 0) { open = -1 }

    Scaffold { padding ->
        Column(Modifier.padding(padding).fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().padding(16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (open >= 0) TextButton(onClick = { open = -1 }) { Text("Back") }
                Text(
                    if (open >= 0) miniApps[open].title else "Pocket Suite",
                    Modifier.weight(1f),
                    style = MaterialTheme.typography.headlineSmall
                )
                if (open < 0) TextButton(onClick = toggleDark) {
                    Text(if (dark) "Light mode" else "Dark mode")
                }
            }
            if (open >= 0) {
                miniApps[open].screen()
            } else {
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
            }
        }
    }
}
'@

Write-Host 'Done. Now press Run in Android Studio.' -ForegroundColor Green
