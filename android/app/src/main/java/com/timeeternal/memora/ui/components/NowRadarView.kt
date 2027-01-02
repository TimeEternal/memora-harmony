package com.timeeternal.memora.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.utils.MemoryFormatters
import java.time.LocalTime

@Composable
fun NowRadarView(
    currentDistrict: String,
    currentGpsLabel: String,
    urgentMemories: List<MemoryCard>,
    nearbyMemories: List<MemoryCard>,
    onOpenDetail: (MemoryCard) -> Unit,
    onQuickAction: (MemoryCard, String) -> Unit,
    onRefreshLocation: () -> Unit,
    modifier: Modifier = Modifier
) {
    val haptic = LocalHapticFeedback.current
    val greeting = remember {
        when (LocalTime.now().hour) {
            in 0..10 -> "早安 · 帮你理清今天要处理的记忆"
            in 11..13 -> "午安 · 看看附近顺路可打卡的好去处"
            in 14..17 -> "下午好 · 留意临近截止的预约与取件"
            else -> "傍晚好 · 适合安排晚饭打卡与顺路取件"
        }
    }

    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(
            start = MemoraThemeTokens.PagePadding,
            end = MemoraThemeTokens.PagePadding,
            top = 4.dp,
            bottom = MemoraThemeTokens.DockBottomClearance
        ),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        // 1. Obsidian Radar Hero Card
        item(key = "radar_hero", contentType = "radar_hero") {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .shadow(14.dp, RoundedCornerShape(22.dp), ambientColor = Color(0x2B12131A), spotColor = Color(0x2B12131A))
                    .clip(RoundedCornerShape(22.dp))
                    .background(
                        Brush.linearGradient(
                            listOf(MemoraThemeTokens.RadarStart, MemoraThemeTokens.RadarMiddle, MemoraThemeTokens.RadarEnd)
                        )
                    )
                    .border(0.8.dp, MemoraThemeTokens.BorderOnDark, RoundedCornerShape(22.dp))
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.AccentMint)
                    )
                    Text(
                        text = "此刻感知 · $currentDistrict",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                        color = MemoraThemeTokens.InkOnDark,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    Box(
                        modifier = Modifier
                            .heightIn(min = 34.dp)
                            .clip(CircleShape)
                            .clickable {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onRefreshLocation()
                            }
                            .padding(horizontal = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "刷新定位 ›",
                            fontSize = 12.sp,
                            color = MemoraThemeTokens.InkMutedOnDark
                        )
                    }
                }

                Text(
                    text = greeting,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = MemoraThemeTokens.InkOnDark
                )

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    RadarStatBox(
                        value = "${urgentMemories.size}",
                        label = "⏰ 待办 / 临时",
                        color = MemoraThemeTokens.CoralOnDark,
                        modifier = Modifier.weight(1f)
                    )
                    RadarStatBox(
                        value = "${nearbyMemories.size}",
                        label = "📍 附近记忆",
                        color = MemoraThemeTokens.MintOnDark,
                        modifier = Modifier.weight(1f)
                    )
                }
            }
        }

        // 2. Urgent / Temporary Cards
        if (urgentMemories.isNotEmpty()) {
            item(key = "urgent_header", contentType = "section_header") {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("立刻处理 · 临时与临近截止", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                    Spacer(modifier = Modifier.weight(1f))
                    Text("${urgentMemories.size} 项", style = MemoraThemeTokens.tabularStyle(12.sp, MemoraThemeTokens.InkMuted))
                }
            }
            items(
                items = urgentMemories,
                key = { "urg_${it.memoryId}" },
                contentType = { "actionable_row" }
            ) { card ->
                ActionableRow(
                    card = card,
                    isUrgent = true,
                    onOpenDetail = onOpenDetail,
                    onQuickAction = onQuickAction
                )
            }
        }

        // 3. Nearby Memories
        item(key = "nearby_header", contentType = "section_header") {
            Row(
                modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("你附近的记忆 · 按距离排序", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = currentGpsLabel,
                    fontSize = 12.sp,
                    color = MemoraThemeTokens.InkMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 150.dp)
                )
            }
        }

        if (nearbyMemories.isEmpty()) {
            item(key = "nearby_empty", contentType = "empty_state") {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                        .background(MemoraThemeTokens.BgCard)
                        .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                        .padding(vertical = 28.dp, horizontal = 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = if (urgentMemories.isNotEmpty()) "附近暂无其他待打卡地点记忆" else "暂时没有附近记忆，出门拍张照或长按底部光球记下想去的地方",
                        fontSize = 13.sp,
                        color = MemoraThemeTokens.InkMuted
                    )
                }
            }
        } else {
            items(
                items = nearbyMemories,
                key = { "near_${it.memoryId}" },
                contentType = { "actionable_row" }
            ) { card ->
                ActionableRow(
                    card = card,
                    isUrgent = false,
                    onOpenDetail = onOpenDetail,
                    onQuickAction = onQuickAction
                )
            }
        }
    }
}

@Composable
private fun RadarStatBox(value: String, label: String, color: Color, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(MemoraThemeTokens.BgStatOnDark)
            .padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(text = value, style = MemoraThemeTokens.tabularStyle(20.sp, color, FontWeight.Bold))
        Text(text = label, fontSize = 12.sp, color = MemoraThemeTokens.InkMutedOnDark)
    }
}

@Composable
private fun ActionableRow(
    card: MemoryCard,
    isUrgent: Boolean,
    onOpenDetail: (MemoryCard) -> Unit,
    onQuickAction: (MemoryCard, String) -> Unit
) {
    val haptic = LocalHapticFeedback.current
    val pres = remember(card.memoryId, card.syncVersion, card.location?.distanceMeters, card.urgencyBadge) {
        MemoryFormatters.resolvePresentation(card)
    }
    val accentTag = if (isUrgent) pres.radarUrgentTag else pres.radarNearbyTag
    val contextText = if (isUrgent) pres.radarUrgentContext else pres.radarNearbyContext

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(6.dp, RoundedCornerShape(MemoraThemeTokens.RadiusCard), ambientColor = MemoraThemeTokens.ShadowCard, spotColor = MemoraThemeTokens.ShadowCard)
            .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .background(MemoraThemeTokens.BgCard)
            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .clickable {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onOpenDetail(card)
            }
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (pres.hasPhoto) {
            MemoryPhotoImage(card = card, cornerRadius = 12.dp, modifier = Modifier.size(56.dp))
        } else {
            Column(
                modifier = Modifier
                    .size(56.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(pres.bgTopColor)
                    .border(0.5.dp, Color(0x14000000), RoundedCornerShape(12.dp)),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(
                    text = pres.badgeTitle,
                    style = MemoraThemeTokens.tabularStyle(13.sp, pres.accentColor, FontWeight.Bold),
                    maxLines = 1
                )
                if (pres.badgeSub.isNotEmpty()) {
                    Text(
                        text = pres.badgeSub,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        color = pres.accentColor.copy(alpha = 0.85f),
                        maxLines = 1
                    )
                }
            }
        }

        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    text = accentTag,
                    style = MemoraThemeTokens.tabularStyle(
                        11.sp,
                        if (isUrgent) MemoraThemeTokens.CoralText else MemoraThemeTokens.MintText,
                        FontWeight.Bold
                    ),
                    maxLines = 1,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(if (isUrgent) MemoraThemeTokens.AccentCoralSoft else MemoraThemeTokens.AccentMintSoft)
                        .padding(horizontal = 7.dp, vertical = 2.dp)
                )
                card.motivationTag?.takeIf { it.isNotEmpty() }?.let { mt ->
                    Text(mt, fontSize = 11.sp, color = MemoraThemeTokens.InkMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            Text(
                text = card.title,
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                color = MemoraThemeTokens.InkPrimary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = contextText,
                fontSize = 12.sp,
                color = MemoraThemeTokens.InkSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        Box(
            modifier = Modifier
                .height(MemoraThemeTokens.ActionHeight)
                .clip(CircleShape)
                .background(MemoraThemeTokens.InkPrimary)
                .clickable {
                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onQuickAction(card, card.primaryActionLabel)
                }
                .padding(horizontal = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(card.primaryActionLabel, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkOnDark)
        }
    }
}
