# Adds the GitHub build file to your project
$ErrorActionPreference = 'Stop'
if (-not (Test-Path (Join-Path $PSScriptRoot 'gradlew.bat'))) {
    Write-Host 'STOP: put this script in your project folder (the one with gradlew.bat in it).' -ForegroundColor Red
    exit 1
}
$dir = Join-Path $PSScriptRoot '.github\workflows'
New-Item -ItemType Directory -Force $dir | Out-Null
$yml = @'
name: Build APK

on:
  push:
    branches: [main, master]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Get the code
        uses: actions/checkout@v4

      - name: Set up Java
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 21

      - name: Set up Gradle
        uses: gradle/actions/setup-gradle@v4

      - name: Allow gradlew to run
        run: chmod +x ./gradlew

      - name: Build debug APK
        run: ./gradlew assembleDebug

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: app-debug
          path: app/build/outputs/apk/debug/app-debug.apk
          if-no-files-found: error
'@
[IO.File]::WriteAllText((Join-Path $dir 'build-apk.yml'), $yml)
Write-Host 'Done. Created .github\workflows\build-apk.yml' -ForegroundColor Green
