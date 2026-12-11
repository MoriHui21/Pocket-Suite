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