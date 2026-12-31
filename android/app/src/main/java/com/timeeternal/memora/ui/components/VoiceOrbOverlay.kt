package com.timeeternal.memora.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.timeeternal.memora.theme.MemoraThemeTokens

@Composable
fun OrbSwitchBanner(
    savedTitle: String,
    onSwitchToAsk: () -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .fillMaxWidth(0.92f)
            .shadow(16.dp, CircleShape, ambientColor = MemoraThemeTokens.ShadowFloat, spotColor = MemoraThemeTokens.ShadowFloat)
            .clip(CircleShape)
            .background(MemoraThemeTokens.BgOverlayFrost)
            .border(1.dp, MemoraThemeTokens.BorderFrost, CircleShape)
            .padding(start = 14.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            modifier = Modifier
                .size(7.dp)
                .clip(CircleShape)
                .background(MemoraThemeTokens.AccentMint)
        )
        Text(
            text = "已存「$savedTitle」",
            fontSize = 12.5.sp,
            fontWeight = FontWeight.Medium,
            color = MemoraThemeTokens.InkPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Box(
            modifier = Modifier
                .heightIn(min = 36.dp)
                .clip(CircleShape)
                .background(MemoraThemeTokens.AccentMintSoft)
                .clickable { onSwitchToAsk() }
                .padding(horizontal = 12.dp, vertical = 6.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = "改为搜回忆",
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                color = MemoraThemeTokens.MintText
            )
        }
    }
}

@Composable
fun GlobalVoiceOrbCapsule(
    isProcessing: Boolean,
    intent: String,
    spokenText: String,
    wavePhase: Float,
    modifier: Modifier = Modifier
) {
    val orbState = when {
        isProcessing -> "thinking"
        intent == "save" -> "save"
        else -> "ask"
    }
    val headline = when {
        isProcessing && intent == "ask" -> "正在回忆你的记忆…"
        isProcessing -> "正在理解并归档…"
        else -> "正在聆听…"
    }
    val (badgeText, badgeBg, badgeColor) = when {
        isProcessing -> Triple("思考中", MemoraThemeTokens.AccentVioletSoft, MemoraThemeTokens.AccentViolet)
        intent == "save" -> Triple("存记忆", MemoraThemeTokens.AccentCoralSoft, MemoraThemeTokens.CoralText)
        else -> Triple("问回忆", MemoraThemeTokens.AccentMintSoft, MemoraThemeTokens.MintText)
    }

    Row(
        modifier = modifier
            .fillMaxWidth(0.92f)
            .shadow(20.dp, RoundedCornerShape(28.dp), ambientColor = MemoraThemeTokens.ShadowFloat, spotColor = MemoraThemeTokens.ShadowFloat)
            .clip(RoundedCornerShape(28.dp))
            .background(MemoraThemeTokens.BgVoiceGlass)
            .border(1.dp, MemoraThemeTokens.BorderFrost, RoundedCornerShape(28.dp))
            .padding(start = 8.dp, end = 16.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        FluidPlasmaOrb(orbState = orbState, orbSize = 68.dp, darkBackdrop = false)
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = headline,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = MemoraThemeTokens.InkPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                Text(
                    text = badgeText,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = badgeColor,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(badgeBg)
                        .padding(horizontal = 8.dp, vertical = 2.5.dp)
                )
            }
            Text(
                text = spokenText.ifEmpty { "试试说「车停在 B2-086」或「杭州烧烤店叫什么」" },
                fontSize = 12.5.sp,
                color = MemoraThemeTokens.InkSecondary,
                lineHeight = 17.5.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            SiriVoiceWaveIndicator(
                wavePhase = wavePhase,
                intent = if (isProcessing) "detecting" else intent
            )
        }
    }
}
