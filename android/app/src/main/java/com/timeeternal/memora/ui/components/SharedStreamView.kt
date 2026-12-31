package com.timeeternal.memora.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.theme.parseHexColor
import com.timeeternal.memora.utils.MemoryFormatters

@Composable
fun SharedStreamView(
    sharedSpaces: List<SpaceItem>,
    sharedMemories: List<MemoryCard>,
    selectedSharedSpaceId: String,
    onSelectSharedSpace: (String) -> Unit,
    onOpenDetail: (MemoryCard) -> Unit,
    onCopyInviteCode: (SpaceItem) -> Unit,
    onOpenCreateSpace: () -> Unit,
    modifier: Modifier = Modifier
) {
    val haptic = LocalHapticFeedback.current
    val filtered = if (selectedSharedSpaceId.isEmpty()) sharedMemories else sharedMemories.filter { it.spaceId == selectedSharedSpaceId }
    val activeSpace = sharedSpaces.firstOrNull { it.spaceId == selectedSharedSpaceId }

    Column(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(top = 4.dp, bottom = MemoraThemeTokens.DockBottomClearance),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        // Horizontal Circle Filter Pills
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = MemoraThemeTokens.PagePadding),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            val allActive = selectedSharedSpaceId.isEmpty()
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (allActive) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.BgCard)
                    .border(0.5.dp, MemoraThemeTokens.BorderHairline, CircleShape)
                    .clickable {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onSelectSharedSpace("")
                    }
                    .padding(horizontal = 14.dp, vertical = 7.dp)
            ) {
                Text(
                    "全部共享",
                    fontSize = 12.5.sp,
                    fontWeight = if (allActive) FontWeight.Bold else FontWeight.Normal,
                    color = if (allActive) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkSecondary
                )
            }
            sharedSpaces.forEach { sp ->
                val active = selectedSharedSpaceId == sp.spaceId
                Row(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.BgCard)
                        .border(0.5.dp, MemoraThemeTokens.BorderHairline, CircleShape)
                        .clickable {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSelectSharedSpace(sp.spaceId)
                        }
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Box(modifier = Modifier.size(7.dp).clip(CircleShape).background(MemoraThemeTokens.AccentMint))
                    Text(
                        "${sp.name} · ${sp.memberCount}人",
                        style = MemoraThemeTokens.tabularStyle(
                            12.5.sp,
                            if (active) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkPrimary,
                            if (active) FontWeight.Bold else FontWeight.Normal
                        )
                    )
                }
            }
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.AccentMintSoft)
                    .clickable {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onOpenCreateSpace()
                    }
                    .padding(horizontal = 12.dp, vertical = 7.dp)
            ) {
                Text("+ 新建共享", fontSize = 12.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.MintText)
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = MemoraThemeTokens.PagePadding),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            if (activeSpace != null) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(MemoraThemeTokens.BgCard)
                        .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(14.dp))
                        .padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("《${activeSpace.name}》协作空间", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                        Text(
                            "成员 ${activeSpace.memberCount} 人 · 邀请码 ${activeSpace.inviteCode ?: "未生成"}",
                            style = MemoraThemeTokens.tabularStyle(12.sp, MemoraThemeTokens.InkMuted)
                        )
                    }
                    Box(
                        modifier = Modifier
                            .height(34.dp)
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.InkPrimary)
                            .clickable { onCopyInviteCode(activeSpace) }
                            .padding(horizontal = 12.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("复制邀请码", fontSize = 12.sp, color = MemoraThemeTokens.InkOnDark)
                    }
                }
            }

            if (filtered.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                        .background(MemoraThemeTokens.BgCard)
                        .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                        .padding(vertical = 32.dp, horizontal = 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        "这个共享空间还没有记忆\n长按底部光球或选图，自动同步给家人和朋友",
                        fontSize = 13.sp,
                        color = MemoraThemeTokens.InkMuted
                    )
                }
            } else {
                filtered.forEach { card ->
                    Column(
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
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(24.dp)
                                    .clip(CircleShape)
                                    .background(MemoraThemeTokens.AccentMint),
                                contentAlignment = Alignment.Center
                            ) {
                                Text("我", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
                            }
                            Text("分享到《${card.spaceName}》", fontSize = 12.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                            Spacer(modifier = Modifier.weight(1f))
                            Text(card.updatedAtLabel, fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                        }

                        if (MemoryFormatters.hasCardPhoto(card)) {
                            MemoryPhotoImage(card = card, cornerRadius = 12.dp, modifier = Modifier.fillMaxWidth().height(168.dp))
                        } else {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(110.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(parseHexColor(card.heroBgHex, MemoraThemeTokens.BgSubtle)),
                                verticalArrangement = Arrangement.Center,
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(card.heroHeadline, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = parseHexColor(card.heroAccentHex, MemoraThemeTokens.InkPrimary))
                                Text(card.heroSubline, fontSize = 12.sp, color = MemoraThemeTokens.InkSecondary)
                            }
                        }

                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(card.title, fontSize = 15.5.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                            Text(
                                card.userNote,
                                fontSize = 13.sp,
                                color = MemoraThemeTokens.InkSecondary,
                                lineHeight = 19.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        }

                        if (card.location != null) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(
                                    card.location.locationName,
                                    fontSize = 12.sp,
                                    color = MemoraThemeTokens.InkSecondary,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(MemoraThemeTokens.BgSubtle)
                                        .padding(horizontal = 9.dp, vertical = 4.dp)
                                )
                                card.motivationTag?.takeIf { it.isNotEmpty() }?.let { mt ->
                                    Text(
                                        mt,
                                        fontSize = 12.sp,
                                        color = MemoraThemeTokens.AccentViolet,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(MemoraThemeTokens.AccentVioletSoft)
                                            .padding(horizontal = 8.dp, vertical = 4.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
