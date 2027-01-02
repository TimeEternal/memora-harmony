package com.timeeternal.memora.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Memora (拾忆) Flagship Design Tokens.
 * Aesthetic: Warm Alabaster & Obsidian Gallery — 1:1 parity with HarmonyOS MemoraTheme.ets.
 */
object MemoraThemeTokens {
    // Surfaces
    val BgCanvas = Color(0xFFF6F5F2)
    val BgCard = Color(0xFFFFFFFF)
    val BgSubtle = Color(0xFFEFECE7)
    val BgObsidian = Color(0xFF12131A)
    val BgObsidianElevated = Color(0xFF1A1C28)
    val BgOverlayFrost = Color(0xE8FFFFFF)
    val BgVoiceGlass = Color(0xE6FFFFFF)
    val BgDarkGlass = Color(0xB312131A)

    // Borders & Dividers
    val BorderHairline = Color(0xFFE8E5DF)
    val BorderStrong = Color(0xFFDDD8CF)
    val BorderFrost = Color(0xF0FFFFFF)
    val BorderOnDark = Color(0x26FFFFFF)
    val ShadowCard = Color(0x1412131A)
    val ShadowFloat = Color(0x2412131A)

    // Ink Typography
    val InkPrimary = Color(0xFF141418)
    val InkSecondary = Color(0xFF575B66)
    val InkMuted = Color(0xFF676C77)
    val InkDisabled = Color(0xFF676C77)
    val InkOnDark = Color(0xFFFFFFFF)
    val InkMutedOnDark = Color(0xFFA1A6B3)
    val BgDisabled = Color(0xFFE5E7EB)

    // Micro-accents
    val AccentCoral = Color(0xFFF43F5E)
    val AccentCoralSoft = Color(0xFFFFF1F2)
    val CoralText = Color(0xFFBE123C)
    val CoralOnDark = Color(0xFFFF6B81)

    val AccentMint = Color(0xFF0D9488)
    val AccentMintSoft = Color(0xFFE6F7F5)
    val MintText = Color(0xFF0F766E)
    val MintOnDark = Color(0xFF5EEAD4)

    val AccentAmber = Color(0xFFD97706)
    val AccentAmberSoft = Color(0xFFFEF3C7)

    val AccentViolet = Color(0xFF7C3AED)
    val AccentVioletSoft = Color(0xFFF3EEFF)

    val AccentBlue = Color(0xFF2563EB)
    val AccentBlueSoft = Color(0xFFEFF6FF)

    // Obsidian Radar Gradient
    val RadarStart = Color(0xFF121420)
    val RadarMiddle = Color(0xFF1D1930)
    val RadarEnd = Color(0xFF122226)
    val BgStatOnDark = Color(0x1FFFFFFF)

    // Insight Panel
    val InsightBg = Color(0xFFF8F7FF)
    val InsightBorder = Color(0xFFE9E5FF)

    // Radii
    val RadiusCard: Dp = 18.dp
    val RadiusSheet: Dp = 28.dp
    val RadiusDock: Dp = 32.dp
    val RadiusSmall: Dp = 10.dp

    // Spacing
    val PagePadding: Dp = 16.dp
    val GridGap: Dp = 12.dp
    val ActionHeight: Dp = 44.dp
    val DockBottomClearance: Dp = 112.dp

    fun tabularStyle(
        fontSize: TextUnit,
        color: Color,
        fontWeight: FontWeight = FontWeight.Normal,
        lineHeight: TextUnit = TextUnit.Unspecified
    ): TextStyle = TextStyle(
        fontSize = fontSize,
        color = color,
        fontWeight = fontWeight,
        lineHeight = lineHeight,
        fontFeatureSettings = "tnum"
    )
}

private val parsedHexColorCache = java.util.concurrent.ConcurrentHashMap<String, Color>(32)

fun parseHexColor(hex: String, fallback: Color = MemoraThemeTokens.BgSubtle): Color {
    val key = hex.trim()
    if (key.isEmpty()) return fallback
    parsedHexColorCache[key]?.let { return it }
    val clean = key.removePrefix("#")
    val parsed = when (clean.length) {
        6 -> clean.toLongOrNull(16)?.let { Color((0xFF000000L or it)) }
        8 -> clean.toLongOrNull(16)?.let { Color(it) }
        else -> null
    } ?: return fallback
    if (parsedHexColorCache.size < 128) {
        parsedHexColorCache[key] = parsed
    }
    return parsed
}

private val MemoraLightScheme = lightColorScheme(
    primary = MemoraThemeTokens.BgObsidian,
    onPrimary = MemoraThemeTokens.InkOnDark,
    secondary = MemoraThemeTokens.AccentMint,
    onSecondary = MemoraThemeTokens.InkOnDark,
    tertiary = MemoraThemeTokens.AccentViolet,
    background = MemoraThemeTokens.BgCanvas,
    onBackground = MemoraThemeTokens.InkPrimary,
    surface = MemoraThemeTokens.BgCard,
    onSurface = MemoraThemeTokens.InkPrimary,
    surfaceVariant = MemoraThemeTokens.BgSubtle,
    onSurfaceVariant = MemoraThemeTokens.InkSecondary,
    error = MemoraThemeTokens.AccentCoral,
    outline = MemoraThemeTokens.BorderHairline
)

@Composable
fun MemoraTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = MemoraLightScheme,
        content = content
    )
}
