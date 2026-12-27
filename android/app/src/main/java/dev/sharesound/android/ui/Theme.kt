package dev.sharesound.android.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/**
 * Black, white and grey, like the Mac app. Follows the phone's light/dark setting.
 */
@Composable
fun ShareSoundTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val colors = when {
        dark -> darkColorScheme(
            primary = Color.White, onPrimary = Color.Black,
            primaryContainer = Color(0xFF2C2C2E), onPrimaryContainer = Color.White,
            background = Color.Black, onBackground = Color.White,
            surface = Color.Black, onSurface = Color.White,
            surfaceVariant = Color(0xFF3A3A3C), onSurfaceVariant = Color(0xFFB0B0B5),
            surfaceContainer = Color(0xFF1C1C1E), errorContainer = Color(0xFF3A3A3C),
            onErrorContainer = Color.White,
        )
        else -> lightColorScheme(
            primary = Color.Black, onPrimary = Color.White,
            primaryContainer = Color(0xFFE2E2E6), onPrimaryContainer = Color.Black,
            background = Color(0xFFF5F5F7), onBackground = Color.Black,
            surface = Color(0xFFF5F5F7), onSurface = Color.Black,
            surfaceVariant = Color(0xFFD9D9DD), onSurfaceVariant = Color(0xFF5E5E63),
            surfaceContainer = Color.White, errorContainer = Color(0xFFD9D9DD),
            onErrorContainer = Color.Black,
        )
    }
    MaterialTheme(
        colorScheme = colors,
        shapes = Shapes(
            medium = RoundedCornerShape(20.dp),
            large = RoundedCornerShape(28.dp),
            extraLarge = RoundedCornerShape(32.dp),
        ),
        content = content,
    )
}
