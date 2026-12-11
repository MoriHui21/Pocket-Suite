package com.pocketsuite.app

import androidx.compose.runtime.Composable
import com.pocketsuite.app.planner.PlannerScreen
import com.pocketsuite.app.notes.NotesScreen
import com.pocketsuite.app.money.MoneyScreen
import com.pocketsuite.app.food.FoodScreen
import com.pocketsuite.app.scanscore.ScanScoreScreen
import com.pocketsuite.app.sleep.SleepScreen
import com.pocketsuite.app.scanner.ScannerScreen
import com.pocketsuite.app.files.FilesScreen
import com.pocketsuite.app.photo.PhotoScreen
import com.pocketsuite.app.walks.WalksScreen
import com.pocketsuite.app.routines.RoutinesScreen
import com.pocketsuite.app.vault.VaultScreen

class MiniApp(val title: String, val about: String, val screen: @Composable () -> Unit)

val miniApps = listOf(
    MiniApp("Planner", "Tasks and habits") { PlannerScreen() },
    MiniApp("Notes", "Lists and ideas") { NotesScreen() },
    MiniApp("Money", "Budget envelopes") { MoneyScreen() },
    MiniApp("Food", "Food diary") { FoodScreen() },
    MiniApp("Scan & Score", "Check a barcode") { ScanScoreScreen() },
    MiniApp("Sleep", "Alarm and sleep log") { SleepScreen() },
    MiniApp("Scanner", "Paper to PDF") { ScannerScreen() },
    MiniApp("Files", "Browse and move") { FilesScreen() },
    MiniApp("Photo", "Crop and adjust") { PhotoScreen() },
    MiniApp("Walks", "Record a route") { WalksScreen() },
    MiniApp("Routines", "When this, do that") { RoutinesScreen() },
    MiniApp("Vault", "Passwords") { VaultScreen() },
)