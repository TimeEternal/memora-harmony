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
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryPrivacyConst
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.utils.CardHeroModel
import com.timeeternal.memora.utils.MemoryCardPresentation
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

    val pres = remember(
        card.memoryId,
        card.syncVersion,
        card.location?.distanceMeters,
        card.urgencyBadge,
        card.threadCount
    ) {
        MemoryFormatters.resolvePresentation(card)
    }
    val heroH = pres.clampedHeroHeightDp.dp

    Column(
        modifier = modifier
            .fillMaxWidth()
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
                alpha = if (pressed) 0.93f else 1f
            }
            .shadow(
                8.dp,
                RoundedCornerShape(MemoraThemeTokens.RadiusCard),
                ambientColor = MemoraThemeTokens.ShadowCard,
                spotColor = MemoraThemeTokens.ShadowCard
            )
            .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .background(MemoraThemeTokens.BgCard)
            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .clickable(interactionSource = interactionSource, indication = null) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick(card)
            }
    ) {
        Box(modifier = Modifier.fillMaxWidth().height(heroH)) {
            when (val hero = pres.hero) {
                CardHeroModel.Photo -> {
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
                }

                is CardHeroModel.CodeVoucher -> NonPhotoHeroSurface(
                    pres = pres,
                    eyebrow = hero.eyebrow,
                    headline = hero.headline,
                    subline = hero.subline,
                    hasLocationPill = pres.locationPill != null
                )

                is CardHeroModel.NoticeUpdate -> NonPhotoHeroSurface(
                    pres = pres,
                    eyebrow = hero.eyebrow,
                    headline = hero.headline,
                    subline = hero.subline,
                    hasLocationPill = pres.locationPill != null
                )

                is CardHeroModel.PrivateVault -> NonPhotoHeroSurface(
                    pres = pres,
                    eyebrow = hero.eyebrow,
                    headline = hero.headline,
                    subline = hero.subline,
                    hasLocationPill = pres.locationPill != null
                )

                is CardHeroModel.EditorialSummary -> NonPhotoHeroSurface(
                    pres = pres,
                    eyebrow = hero.eyebrow,
                    headline = hero.headline,
                    subline = hero.subline,
                    hasLocationPill = pres.locationPill != null
                )
            }

            // Corner-aligned overlay pills (pre-formatted in MemoryCardPresentation)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(heroH)
                    .padding(8.dp),
                verticalArrangement = Arrangement.SpaceBetween
            ) {
                Row(modifier = Modifier.fillMaxWidth()) {
                    pres.locationPill?.let { locLabel ->
                        Text(
                            text = locLabel,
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
                    pres.urgencyPill?.let { urgLabel ->
                        Text(
                            text = urgLabel,
                            style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Bold),
                            maxLines = 1,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.CoralText)
                                .padding(horizontal = 8.dp, vertical = 3.dp)
                        )
                    }
                    Spacer(modifier = Modifier.weight(1f))
                    pres.relationOrThreadPill?.let { relLabel ->
                        Text(
                            text = relLabel,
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
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(
                                when {
                                    card.privacy == MemoryPrivacyConst.LOCAL_ONLY -> MemoraThemeTokens.InkMuted
                                    card.isSharedSpace -> MemoraThemeTokens.AccentMint
                                    else -> MemoraThemeTokens.InkPrimary
                                }
                            )
                    )
                    Text(
                        text = "${pres.spacePrefixSymbol} ${pres.spaceDisplayLabel}",
                        fontSize = 12.sp,
                        color = MemoraThemeTokens.InkMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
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

@Composable
private fun NonPhotoHeroSurface(
    pres: MemoryCardPresentation,
    eyebrow: String,
    headline: String,
    subline: String,
    hasLocationPill: Boolean
) {
    val heroH = pres.clampedHeroHeightDp.dp
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .height(heroH)
            .background(Brush.linearGradient(listOf(pres.bgTopColor, MemoraThemeTokens.BgCard)))
            .padding(
                start = 12.dp,
                end = 12.dp,
                top = if (hasLocationPill) 30.dp else 14.dp,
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
                color = pres.accentColor.copy(alpha = 0.85f)
            ),
            modifier = Modifier
                .clip(CircleShape)
                .background(Color(0x14000000))
                .padding(horizontal = 8.dp, vertical = 2.5.dp)
        )
        Text(
            text = headline,
            style = MemoraThemeTokens.tabularStyle(
                fontSize = if (pres.isProminentCodeHero) 22.sp else 15.5.sp,
                color = pres.accentColor,
                fontWeight = FontWeight.Bold
            ),
            textAlign = TextAlign.Center,
            maxLines = 2
        )
        Text(
            text = subline,
            fontSize = 12.sp,
            color = MemoraThemeTokens.InkSecondary,
            textAlign = TextAlign.Center,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}
