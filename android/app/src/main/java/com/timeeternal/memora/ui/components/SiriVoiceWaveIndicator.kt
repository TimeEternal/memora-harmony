package com.timeeternal.memora.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlin.math.sin

private val ASK_PALETTE = listOf(
    Color(0xFF0D9488), Color(0xFF14B8A6), Color(0xFF5EEAD4),
    Color(0xFF38BDF8), Color(0xFF2DD4BF), Color(0xFF0EA5E9), Color(0xFF14B8A6)
)
private val SAVE_PALETTE = listOf(
    Color(0xFFF43F5E), Color(0xFFFB7185), Color(0xFFFB923C),
    Color(0xFFE879F9), Color(0xFFA855F7), Color(0xFFF43F5E), Color(0xFFFB923C)
)
private val AURORA_PALETTE = listOf(
    Color(0xFF7C3AED), Color(0xFFA855F7), Color(0xFF2DD4BF),
    Color(0xFF38BDF8), Color(0xFFF43F5E), Color(0xFF14B8A6), Color(0xFF8B5CF6)
)
private val ENVELOPES = listOf(0.55f, 0.78f, 0.96f, 1.0f, 0.9f, 0.74f, 0.52f)

@Composable
fun SiriVoiceWaveIndicator(
    wavePhase: Float,
    intent: String = "detecting",
    modifier: Modifier = Modifier
) {
    val palette = when (intent) {
        "ask" -> ASK_PALETTE
        "save" -> SAVE_PALETTE
        else -> AURORA_PALETTE
    }
    Row(
        modifier = modifier.height(32.dp),
        horizontalArrangement = Arrangement.spacedBy(3.5.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        for (idx in 0..6) {
            val osc = abs(sin(wavePhase * 1.15f + idx * 0.9f))
            val h = (7f + (19f * osc + 5f) * ENVELOPES[idx]).dp
            Box(
                modifier = Modifier
                    .width(3.5.dp)
                    .height(h)
                    .clip(RoundedCornerShape(2.dp))
                    .background(palette[idx % palette.size])
            )
        }
    }
}
