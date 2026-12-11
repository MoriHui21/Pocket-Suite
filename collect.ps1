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