package com.basir.android.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp

/** The iPhone app's palette (BasirPalette), value for value: light, dark, and both with high contrast. */
@Immutable
data class Palette(
    val cyan: Color, val primaryText: Color, val secondaryText: Color, val tertiaryText: Color, val onAccent: Color,
    val background: Color, val surface: Color, val subtleFill: Color, val stroke: Color,
    val success: Color, val warning: Color, val danger: Color, val dark: Boolean, val high: Boolean,
) { val accent get() = cyan }

private fun rgb(r: Double, g: Double, b: Double) = Color(r.toFloat(), g.toFloat(), b.toFloat())
private fun white(a: Double) = Color(1f, 1f, 1f, a.toFloat())
private fun black(a: Double) = Color(0f, 0f, 0f, a.toFloat())

val LightPalette = Palette(rgb(0.00, 0.44, 0.58), rgb(0.06, 0.08, 0.11), rgb(0.25, 0.29, 0.34), rgb(0.36, 0.40, 0.45), Color.White,
    rgb(0.955, 0.965, 0.975), Color.White, black(0.045), black(0.10),
    rgb(0.00, 0.48, 0.24), rgb(0.66, 0.34, 0.00), rgb(0.72, 0.10, 0.12), dark = false, high = false)
val DarkPalette = Palette(rgb(0.36, 0.86, 1.00), Color.White, white(0.78), white(0.62), rgb(0.00, 0.10, 0.14),
    rgb(0.020, 0.035, 0.060), rgb(0.075, 0.085, 0.105), white(0.075), white(0.12),
    rgb(0.36, 0.86, 0.55), rgb(1.00, 0.70, 0.30), rgb(1.00, 0.52, 0.52), dark = true, high = false)
val LightHighPalette = Palette(rgb(0.00, 0.30, 0.42), Color.Black, rgb(0.10, 0.12, 0.15), rgb(0.18, 0.20, 0.24), Color.White,
    Color.White, Color.White, black(0.08), black(0.75),
    rgb(0.00, 0.36, 0.16), rgb(0.50, 0.24, 0.00), rgb(0.55, 0.00, 0.04), dark = false, high = true)
val DarkHighPalette = Palette(rgb(0.62, 0.95, 1.00), Color.White, white(0.94), white(0.86), Color.Black,
    Color.Black, rgb(0.04, 0.04, 0.05), white(0.14), white(0.80),
    rgb(0.55, 1.00, 0.70), rgb(1.00, 0.82, 0.50), rgb(1.00, 0.72, 0.72), dark = true, high = true)

val LocalPalette = staticCompositionLocalOf { DarkPalette }

/** Settings › Appearance: "system", "light" or "dark", and high contrast. Changes apply at once. */
object Appearance {
    val mode = mutableStateOf("system")
    val highContrast = mutableStateOf(false)
}

// Short names used across the screens.
val Accent: Color @Composable get() = LocalPalette.current.cyan
val Background: Color @Composable get() = LocalPalette.current.background
val Surface: Color @Composable get() = LocalPalette.current.surface
val Muted: Color @Composable get() = LocalPalette.current.secondaryText
val Warning: Color @Composable get() = LocalPalette.current.warning
val Danger: Color @Composable get() = LocalPalette.current.danger
val Success: Color @Composable get() = LocalPalette.current.success

/** iOS text styles in points (the iPhone's default sizes). */
object TextStyles {
    val largeTitle = TextStyle(fontSize = 34.sp, fontWeight = FontWeight.Bold, lineHeight = 41.sp)
    val title2 = TextStyle(fontSize = 22.sp, fontWeight = FontWeight.Bold, lineHeight = 28.sp)
    val title3 = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold, lineHeight = 25.sp)
    val headline = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, lineHeight = 22.sp)
    val body = TextStyle(fontSize = 17.sp, lineHeight = 22.sp)
    val callout = TextStyle(fontSize = 16.sp, lineHeight = 21.sp)
    val subheadline = TextStyle(fontSize = 15.sp, lineHeight = 20.sp)
    val footnote = TextStyle(fontSize = 13.sp, lineHeight = 18.sp)
    val caption = TextStyle(fontSize = 12.sp, lineHeight = 16.sp)
}

@Composable
fun BasirTheme(content: @Composable () -> Unit) {
    val dark = when (Appearance.mode.value) { "light" -> false; "dark" -> true; else -> isSystemInDarkTheme() }
    val p = when {
        dark && Appearance.highContrast.value -> DarkHighPalette
        dark -> DarkPalette
        Appearance.highContrast.value -> LightHighPalette
        else -> LightPalette
    }
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = p.cyan, onPrimary = p.onAccent, secondary = p.cyan, background = p.background, onBackground = p.primaryText,
        surface = p.surface, onSurface = p.primaryText, surfaceVariant = p.subtleFill, onSurfaceVariant = p.secondaryText,
        surfaceContainer = p.surface, surfaceContainerHigh = p.surface, surfaceContainerHighest = p.surface,
        surfaceContainerLow = p.surface, outline = p.stroke, outlineVariant = p.stroke, error = p.danger,
    )
    val typography = Typography(
        headlineLarge = TextStyles.largeTitle, titleLarge = TextStyles.title2, titleMedium = TextStyles.headline,
        bodyLarge = TextStyles.body, bodyMedium = TextStyles.subheadline, bodySmall = TextStyles.footnote,
        labelLarge = TextStyles.headline, labelMedium = TextStyles.caption, labelSmall = TextStyles.caption,
    )
    CompositionLocalProvider(LocalPalette provides p) {
        MaterialTheme(colorScheme = scheme, typography = typography) {
            // Basir is an Arabic app: right-to-left whatever the phone's language.
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, content = content)
        }
    }
}
