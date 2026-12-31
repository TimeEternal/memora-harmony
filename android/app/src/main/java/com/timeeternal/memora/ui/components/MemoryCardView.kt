package com.timeeternal.memora.ui.components

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.theme.parseHexColor
import com.timeeternal.memora.utils.MemoryFormatters

@Composable
fun MemoryCardView(
    card: MemoryCard,
    onClick: (MemoryCard) -> Unit,
    modifier: Modifier = Modifier
) {
    val haptic = LocalHapticFeedback.current
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.965f else 1f,
        animationSpec = spring(dampingRatio = 0.75f, stiffness = 420f),
        label = "cardScale"
    )
    val heroH = card.heroHeight.coerceIn(112, 220).dp
    val accentColor = parseHexColor(card.heroAccentHex, MemoraThemeTokens.InkPrimary)
    val bgTop = parseHexColor(card.heroBgHex, MemoraThemeTokens.BgSubtle)

    val eyebrow = when {
        card.privacy == "local_only" -> "PRIVATE"
        card.visualKind == CardVisualKindConst.VOUCHER -> "VOUCHER"
        card.visualKind == CardVisualKindConst.PICKUP_CODE -> "PICKUP"
        card.visualKind == CardVisualKindConst.NOTICE_STACK -> "UPDATE"
        else -> card.category.uppercase()
    }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
                alpha = if (pressed) 0.93f else 1f
            }
            .shadow(8.dp, RoundedCornerShape(MemoraThemeTokens.RadiusCard), ambientColor = MemoraThemeTokens.ShadowCard, spotColor = MemoraThemeTokens.ShadowCard)
            .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .background(MemoraThemeTokens.BgCard)
            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .clickable(interactionSource = interactionSource, indication = null) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick(card)
            }
    ) {
        Box(modifier = Modifier.fillMaxWidth().height(heroH)) {
            if (MemoryFormatters.hasCardPhoto(card)) {
                MemoryPhotoImage(
                    card = card,
                    modifier = Modifier.fillMaxWidth().height(heroH)
                )
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .height(54.dp)
                        .background(Brush.verticalGradient(listOf(Color.Transparent, Color(0x6612131A))))
                )
            } else {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(heroH)
                        .background(Brush.linearGradient(listOf(bgTop, MemoraThemeTokens.BgCard)))
                        .padding(
                            start = 12.dp,
                            end = 12.dp,
                            top = if (card.location != null) 30.dp else 14.dp,
                            bottom = 26.dp
                        ),
                    verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = eyebrow,
                        style = TextStyle(
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = 1.2.sp,
                            color = accentColor.copy(alpha = 0.85f)
                        ),
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color(0x14000000))
                            .padding(horizontal = 8.dp, vertical = 2.5.dp)
                    )
                    Text(
                        text = card.heroHeadline,
                        style = MemoraThemeTokens.tabularStyle(
                            fontSize = if (card.visualKind == CardVisualKindConst.VOUCHER || card.visualKind == CardVisualKindConst.PICKUP_CODE) 22.sp else 15.5.sp,
                            color = accentColor,
                            fontWeight = FontWeight.Bold
                        ),
                        textAlign = TextAlign.Center,
                        maxLines = 2
                    )
                    Text(
                        text = card.heroSubline,
                        fontSize = 12.sp,
                        color = MemoraThemeTokens.InkSecondary,
                        textAlign = TextAlign.Center,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }

            // Corner-aligned overlay pills
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(heroH)
                    .padding(8.dp),
                verticalArrangement = Arrangement.SpaceBetween
            ) {
                Row(modifier = Modifier.fillMaxWidth()) {
                    if (card.location != null) {
                        val distLabel = card.location.distanceMeters?.let { " ${MemoryFormatters.formatDistance(it)}" }.orEmpty()
                        Text(
                            text = "${card.location.businessDistrict.replace("商圈", "")}$distLabel",
                            style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Medium),
                            maxLines = 1,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.BgDarkGlass)
                                .border(0.5.dp, Color(0x33FFFFFF), CircleShape)
                                .padding(horizontal = 8.dp, vertical = 3.5.dp)
                        )
                    }
                    Spacer(modifier = Modifier.weight(1f))
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.Bottom
                ) {
                    if (!card.urgencyBadge.isNullOrEmpty()) {
                        Text(
                            text = card.urgencyBadge,
                            style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Bold),
                            maxLines = 1,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.CoralText)
                                .padding(horizontal = 8.dp, vertical = 3.dp)
                        )
                    }
                    Spacer(modifier = Modifier.weight(1f))
                    val relCount = card.relatedMemoryIds?.size ?: 0
                    if (relCount > 0) {
                        Text(
                            text = "关联$relCount",
                            style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Medium),
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.BgDarkGlass)
                                .padding(horizontal = 7.dp, vertical = 3.dp)
                        )
                    } else if (card.threadCount > 1) {
                        Text(
                            text = "${card.threadCount}张",
                            style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Medium),
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.BgDarkGlass)
                                .padding(horizontal = 7.dp, vertical = 3.dp)
                        )
                    }
                }
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 11.dp, end = 11.dp, top = 10.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(7.dp)
        ) {
            Text(
                text = card.title,
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                color = MemoraThemeTokens.InkPrimary,
                lineHeight = 20.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(
                                when {
                                    card.privacy == "local_only" -> MemoraThemeTokens.InkMuted
                                    card.isSharedSpace -> MemoraThemeTokens.AccentMint
                                    else -> MemoraThemeTokens.InkPrimary
                                }
                            )
                    )
                    Text(
                        text = if (card.privacy == "local_only") "仅存本机" else card.spaceName,
                        fontSize = 12.sp,
                        color = MemoraThemeTokens.InkMuted,
                        maxLines = 1
                    )
                }
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = card.updatedAtLabel,
                    fontSize = 12.sp,
                    color = MemoraThemeTokens.InkMuted
                )
            }
        }
    }
}
