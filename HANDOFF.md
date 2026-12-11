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
agp = "9.5.3"
coreKtx = "1.10.1"
junit = "4.13.2"
junitVersion = "1.1.5"
espressoCore = "3.5.1"
lifecycleRuntimeKtx = "2.6.1"
activityCompose = "1.8.0"
kotlin = "2.2.10"
composeBom = "2026.02.01"
```

## Scripts
- apply_NN.ps1: writes that chat's files
- collect.ps1 [-Part name]: makes collected.txt to upload

## Known bugs
- None recorded

## Later ideas
- None yet