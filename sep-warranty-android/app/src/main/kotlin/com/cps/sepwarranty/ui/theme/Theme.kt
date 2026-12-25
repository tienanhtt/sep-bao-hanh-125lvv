package com.cps.sepwarranty.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// Clean Soft Charcoal Dark Mode tuned for OPPO Find X9 Pro OLED (hơi đen, không đen kịt)
private val SoftDarkScheme = darkColorScheme(
    primary = Color(0xFF60A5FA),
    onPrimary = Color(0xFF0F172A),
    secondary = Color(0xFF38BDF8),
    background = Color(0xFF141B29),
    surface = Color(0xFF1E293B),
    surfaceContainerLow = Color(0xFF1E293B),
    surfaceVariant = Color(0xFF2A364B),
    outlineVariant = Color(0x22FFFFFF),
    onBackground = Color(0xFFF8FAFC),
    onSurface = Color(0xFFF8FAFC),
    onSurfaceVariant = Color(0xFFCBD5E1)
)

@Composable
fun SepWarrantyTheme(
    content: @Composable () -> Unit
) {
    MaterialTheme(
        colorScheme = SoftDarkScheme,
        content = content
    )
}
