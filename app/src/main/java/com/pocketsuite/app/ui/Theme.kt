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