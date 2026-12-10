package com.basir.android.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection

val Accent = Color(0xFF5CDCFF)
val Background = Color(0xFF05090F)
val Surface = Color(0xFF131820)
val Muted = Color(0xFFC3CCD6)
val Warning = Color(0xFFFFC266)
val Danger = Color(0xFFFF8F8F)
val Success = Color(0xFF5CDB8B)

@Composable
fun BasirTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Accent, onPrimary = Color(0xFF00222C), background = Background, onBackground = Color.White,
            surface = Surface, onSurface = Color.White, surfaceVariant = Color(0xFF1C232D), onSurfaceVariant = Muted,
            error = Danger,
        ),
    ) {
        // Basir is an Arabic app: right-to-left whatever the phone's language.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, content = content)
    }
}
