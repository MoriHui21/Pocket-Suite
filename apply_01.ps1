# Pocket Suite, chat 1. Run from inside the project folder.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$main = Join-Path $root 'app\src\main\java\com\pocketsuite\app\MainActivity.kt'

if (-not (Test-Path $main)) {
    Write-Host "STOP: MainActivity.kt not found. Put this script in the PocketSuite project folder," -ForegroundColor Red
    Write-Host "and check the package name is com.pocketsuite.app. Nothing was changed." -ForegroundColor Red
    exit 1
}

function Save($path, $text) {
    [IO.File]::WriteAllText($path, $text)
    Write-Host "Wrote $path"
}

Save $main @'
package com.pocketsuite.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MaterialTheme {
                Surface(modifier = Modifier.fillMaxSize()) {
                    Box(contentAlignment = Alignment.Center) {
                        Text("Pocket Suite", style = MaterialTheme.typography.headlineMedium)
                    }
                }
            }
        }
    }
}
'@

Save (Join-Path $root 'collect.ps1') @'
# Gathers code into collected.txt for uploading.
# All code:        collect.ps1
# One mini-app:    collect.ps1 -Part notes
param([string]$Part = '')
$root = $PSScriptRoot
$base = Join-Path $root 'app\src\main\java\com\pocketsuite\app'
$folder = Join-Path $base $Part
if (-not (Test-Path $folder)) { Write-Host "No folder called $Part" -ForegroundColor Red; exit 1 }

$files = @(Get-ChildItem $folder -Recurse -File -Filter *.kt)
if ($Part) { $files += Get-Item (Join-Path $base 'MainActivity.kt') }
foreach ($p in 'settings.gradle.kts','build.gradle.kts','app\build.gradle.kts','gradle\libs.versions.toml','app\src\main\AndroidManifest.xml') {
    $full = Join-Path $root $p
    if (Test-Path $full) { $files += Get-Item $full }
}

$out = foreach ($f in $files) {
    "===== $($f.FullName.Substring($root.Length + 1)) ====="
    Get-Content $f.FullName -Raw -Encoding UTF8
}
$out | Set-Content (Join-Path $root 'collected.txt') -Encoding UTF8
Write-Host "Made collected.txt from $($files.Count) files"
'@

# Record the versions Android Studio actually chose
$toml = Join-Path $root 'gradle\libs.versions.toml'
$versions = 'Not found: check gradle\libs.versions.toml'
if (Test-Path $toml) {
    $text = Get-Content $toml -Raw
    $m = [regex]::Match($text, '(?s)\[versions\](.*?)(\r?\n\[|$)')
    if ($m.Success) { $versions = $m.Groups[1].Value.Trim() }
}

$handoff = @'
# Pocket Suite: HANDOFF

## Status
- Chat 1 (setup, empty app, scripts): script applied. Not done until the app opens on the phone.
- Next: chat 2 (home screen, 12 tiles, dark mode)

## Project
- Package: com.pocketsuite.app
- Minimum Android: API 26 (Android 8.0)
- Kotlin + Jetpack Compose, one app module
- Code: app/src/main/java/com/pocketsuite/app/
- Each mini-app gets its own subfolder there (e.g. notes/, planner/)
- Shared parts (database, backup, search, theme): not built yet

## Versions
```
__VERSIONS__
```

## Scripts
- apply_NN.ps1: writes that chat's files
- collect.ps1 [-Part name]: makes collected.txt to upload

## Known bugs
- None recorded

## Later ideas
- None yet
'@
Save (Join-Path $root 'HANDOFF.md') ($handoff.Replace('__VERSIONS__', $versions))

# Keep signing keys and the collected file out of Git
Add-Content (Join-Path $root '.gitignore') "`r`n*.jks`r`n*.keystore`r`ncollected.txt"

Write-Host "Done." -ForegroundColor Green
