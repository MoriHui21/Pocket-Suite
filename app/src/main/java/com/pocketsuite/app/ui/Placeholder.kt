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