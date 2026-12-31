package com.timeeternal.memora.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.timeeternal.memora.R
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.services.storage.RepoSnapshot
import com.timeeternal.memora.theme.MemoraThemeTokens

@Composable
fun SpacesHubView(
    isLoggedIn: Boolean,
    snapshot: RepoSnapshot,
    hasSavedByokKey: Boolean,
    byokModelName: String,
    currentGpsLabel: String,
    onOpenCreateSpace: (defaultTab: String) -> Unit,
    onOpenAccountSheet: () -> Unit,
    onOpenByokSheet: () -> Unit,
    onSelectSpaceAlbum: (SpaceItem) -> Unit,
    onCopySpaceInvite: (SpaceItem) -> Unit,
    onJumpToFilter: (String) -> Unit,
    onRefreshGps: () -> Unit,
    modifier: Modifier = Modifier
) {
    val haptic = LocalHapticFeedback.current
    val spaces = snapshot.spaces
    val leftSpaces = spaces.filterIndexed { i, _ -> i % 2 == 0 }
    val rightSpaces = spaces.filterIndexed { i, _ -> i % 2 == 1 }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(MemoraThemeTokens.BgCanvas)
    ) {
        // Editorial Header
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(start = 18.dp, end = 16.dp, top = 12.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text("空间", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
            Spacer(modifier = Modifier.weight(1f))
            Box(
                modifier = Modifier
                    .height(34.dp)
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.BgCard)
                    .border(0.6.dp, MemoraThemeTokens.BorderStrong, CircleShape)
                    .clickable {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onOpenCreateSpace("join")
                    }
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center
            ) {
                Text("加入", fontSize = 12.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
            }
            Box(
                modifier = Modifier
                    .height(34.dp)
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.BgObsidian)
                    .clickable {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onOpenCreateSpace("create")
                    }
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center
            ) {
                Text("+ 新建", fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 128.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            // Account & Sync Hero Card
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .shadow(6.dp, RoundedCornerShape(20.dp), ambientColor = MemoraThemeTokens.ShadowCard, spotColor = MemoraThemeTokens.ShadowCard)
                    .clip(RoundedCornerShape(20.dp))
                    .background(MemoraThemeTokens.BgCard)
                    .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(20.dp))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Box(modifier = Modifier.size(48.dp)) {
                        Box(
                            modifier = Modifier
                                .size(48.dp)
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.BgObsidian),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("拾", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
                        }
                        Box(
                            modifier = Modifier
                                .align(Alignment.BottomEnd)
                                .size(12.dp)
                                .clip(CircleShape)
                                .background(if (isLoggedIn) MemoraThemeTokens.AccentMint else Color(0xFFCBD5E1))
                                .border(2.dp, MemoraThemeTokens.BgCard, CircleShape)
                        )
                    }
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(
                            if (isLoggedIn) "拾忆云端账户" else "本机体验模式",
                            fontSize = 16.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = MemoraThemeTokens.InkPrimary
                        )
                        Text(
                            if (isLoggedIn) "已开启多端云同步" else "登录开启多端备份与共享空间",
                            fontSize = 12.sp,
                            color = MemoraThemeTokens.InkMuted,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    Box(
                        modifier = Modifier
                            .height(34.dp)
                            .clip(CircleShape)
                            .background(if (isLoggedIn) MemoraThemeTokens.BgSubtle else MemoraThemeTokens.BgObsidian)
                            .clickable {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onOpenAccountSheet()
                            }
                            .padding(horizontal = 14.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            if (isLoggedIn) "账号 ›" else "去登录",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            color = if (isLoggedIn) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.InkOnDark
                        )
                    }
                }

                HorizontalDivider(color = MemoraThemeTokens.BorderHairline)

                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    HubStatTile("${snapshot.getActiveMemories().size}", "有效记忆", MemoraThemeTokens.InkPrimary, Modifier.weight(1f)) {
                        onJumpToFilter("all")
                    }
                    Box(modifier = Modifier.width(0.5.dp).height(26.dp).background(MemoraThemeTokens.BorderHairline))
                    HubStatTile("${spaces.size}", "协作空间", MemoraThemeTokens.InkPrimary, Modifier.weight(1f)) {}
                    Box(modifier = Modifier.width(0.5.dp).height(26.dp).background(MemoraThemeTokens.BorderHairline))
                    HubStatTile("${snapshot.getLocatedMemoryCount()}", "已关联地点", MemoraThemeTokens.AccentMint, Modifier.weight(1f)) {
                        onJumpToFilter("nearby")
                    }
                }
            }

            // 2-Column Visual Spaces Album Grid
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("我的空间", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                    Spacer(modifier = Modifier.weight(1f))
                    Text("${spaces.size} 个空间", style = MemoraThemeTokens.tabularStyle(12.sp, MemoraThemeTokens.InkMuted))
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.Top
                ) {
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        leftSpaces.forEach { sp ->
                            SpaceAlbumCard(sp, snapshot, onSelectSpaceAlbum, onCopySpaceInvite)
                        }
                    }
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        rightSpaces.forEach { sp ->
                            SpaceAlbumCard(sp, snapshot, onSelectSpaceAlbum, onCopySpaceInvite)
                        }
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(172.dp)
                                .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                                .background(MemoraThemeTokens.BgCard)
                                .drawBehind {
                                    drawRoundRect(
                                        color = MemoraThemeTokens.BorderStrong,
                                        style = Stroke(
                                            width = 2f,
                                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(12f, 8f), 0f)
                                        ),
                                        cornerRadius = CornerRadius(MemoraThemeTokens.RadiusCard.toPx())
                                    )
                                }
                                .clickable {
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    onOpenCreateSpace("create")
                                },
                            verticalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterVertically),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text("+", fontSize = 24.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkSecondary)
                            Text("新建空间", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkSecondary)
                            Text("与家人朋友共享", fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                        }
                    }
                }
            }

            // Security & Capabilities Grouped List
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("安全与能力", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkSecondary)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                        .background(MemoraThemeTokens.BgCard)
                        .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
                ) {
                    SettingsRow(
                        title = "本地私密舱",
                        subtitle = "身份证、验证码仅存本机",
                        value = "${snapshot.getPrivateMemoryCount()} 条",
                        showDivider = true,
                        onClick = { onJumpToFilter("private") }
                    )
                    SettingsRow(
                        title = "AI 模型 (BYOK)",
                        subtitle = if (hasSavedByokKey) "已启用 · $byokModelName" else "免费多模态通道运行中",
                        value = if (hasSavedByokKey) "已配置" else "配置",
                        showDivider = true,
                        onClick = onOpenByokSheet
                    )
                    SettingsRow(
                        title = "位置与商圈感知",
                        subtitle = currentGpsLabel,
                        value = "刷新",
                        showDivider = false,
                        onClick = onRefreshGps
                    )
                }

                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        text = if (isLoggedIn) "云同步已连接" else "本地离线模式",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (isLoggedIn) MemoraThemeTokens.MintText else MemoraThemeTokens.InkSecondary,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (isLoggedIn) MemoraThemeTokens.AccentMintSoft else MemoraThemeTokens.BgSubtle)
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                    Text(
                        text = if (hasSavedByokKey) "BYOK 已启用" else "免费容灾通道",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = MemoraThemeTokens.AccentViolet,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.AccentVioletSoft)
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun HubStatTile(value: String, label: String, color: Color, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .clickable { onClick() }
            .padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(value, style = MemoraThemeTokens.tabularStyle(21.sp, color, FontWeight.Bold))
        Text(label, fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
    }
}

@Composable
private fun SpaceAlbumCard(
    sp: SpaceItem,
    snapshot: RepoSnapshot,
    onSelect: (SpaceItem) -> Unit,
    onCopyInvite: (SpaceItem) -> Unit
) {
    val coverCard = snapshot.getSpaceCoverCard(sp.spaceId)
    val coverUri = coverCard?.localImageUri?.takeIf { it.isNotEmpty() } ?: coverCard?.remoteImageUrl?.takeIf { it.isNotEmpty() }
    val hasCover = coverUri != null || sp.spaceId == "space_dining" || sp.spaceId == "space_home"
    val isShared = sp.spaceType == "shared"
    val count = snapshot.getSpaceMemoryCount(sp.spaceId)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(6.dp, RoundedCornerShape(MemoraThemeTokens.RadiusCard), ambientColor = MemoraThemeTokens.ShadowCard, spotColor = MemoraThemeTokens.ShadowCard)
            .clip(RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .background(MemoraThemeTokens.BgCard)
            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(MemoraThemeTokens.RadiusCard))
            .clickable { onSelect(sp) }
    ) {
        Box(modifier = Modifier.fillMaxWidth().height(108.dp)) {
            if (hasCover) {
                when {
                    coverUri != null -> AsyncImage(model = coverUri, contentDescription = sp.name, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                    sp.spaceId == "space_dining" -> Image(painter = painterResource(R.drawable.sample_yakiniku), contentDescription = sp.name, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                    else -> Image(painter = painterResource(R.drawable.sample_desk), contentDescription = sp.name, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                }
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .height(50.dp)
                        .background(Brush.verticalGradient(listOf(Color.Transparent, Color(0x6612131A))))
                )
            } else {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(
                            Brush.linearGradient(
                                if (isShared) listOf(Color(0xFFE2F5F2), Color(0xFFF3FAF9))
                                else listOf(Color(0xFFECE8E1), Color(0xFFF6F4F0))
                            )
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    Box(
                        modifier = Modifier
                            .size(42.dp)
                            .clip(CircleShape)
                            .background(if (isShared) Color(0x260D9488) else Color(0x14141812))
                            .border(1.dp, if (isShared) Color(0x380D9488) else Color(0x1F141418), CircleShape),
                        contentAlignment = Alignment.Center
                    ) {
                        if (isShared) {
                            Row(horizontalArrangement = Arrangement.spacedBy((-5).dp)) {
                                Box(modifier = Modifier.size(12.dp).clip(CircleShape).background(MemoraThemeTokens.AccentMint.copy(alpha = 0.65f)))
                                Box(modifier = Modifier.size(12.dp).clip(CircleShape).background(Color(0xFF2DD4BF).copy(alpha = 0.8f)))
                            }
                        } else {
                            Box(modifier = Modifier.size(12.dp).rotate(45f).clip(RoundedCornerShape(4.dp)).background(Color(0xFF575B66).copy(alpha = 0.55f)))
                        }
                    }
                }
            }

            Column(
                modifier = Modifier.fillMaxSize().padding(8.dp),
                verticalArrangement = Arrangement.SpaceBetween
            ) {
                Row(modifier = Modifier.fillMaxWidth()) {
                    Text(
                        text = if (isShared) "共享 · ${sp.memberCount}人" else "个人",
                        style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Medium),
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (isShared) Color(0xB30D9488) else Color(0x8012131A))
                            .padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                }
                Row(modifier = Modifier.fillMaxWidth()) {
                    Spacer(modifier = Modifier.weight(1f))
                    Text(
                        text = "$count 条",
                        style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Medium),
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color(0x8012131A))
                            .padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                }
            }
        }

        Column(
            modifier = Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 10.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(sp.name, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Box {
                    Box(modifier = Modifier.size(20.dp).clip(CircleShape).background(MemoraThemeTokens.InkPrimary), contentAlignment = Alignment.Center) {
                        Text("我", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
                    }
                    if (isShared) {
                        Box(
                            modifier = Modifier
                                .offset(x = 14.dp)
                                .size(20.dp)
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.AccentMint)
                                .border(1.5.dp, MemoraThemeTokens.BgCard, CircleShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("TA", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
                        }
                    }
                }
                Spacer(modifier = Modifier.weight(1f))
                if (isShared && sp.inviteCode != null) {
                    Text(
                        text = "码 ${sp.inviteCode}",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        color = MemoraThemeTokens.InkSecondary,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.BgSubtle)
                            .clickable { onCopyInvite(sp) }
                            .padding(horizontal = 7.dp, vertical = 3.dp)
                    )
                } else {
                    Text("默认", fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                }
            }
        }
    }
}

@Composable
private fun SettingsRow(title: String, subtitle: String, value: String, showDivider: Boolean, onClick: () -> Unit) {
    Column {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable { onClick() }
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, fontSize = 14.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                Text(subtitle, fontSize = 12.sp, color = MemoraThemeTokens.InkMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(value, style = MemoraThemeTokens.tabularStyle(13.sp, MemoraThemeTokens.InkSecondary))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MemoraThemeTokens.InkMuted, modifier = Modifier.size(18.dp))
        }
        if (showDivider) {
            HorizontalDivider(color = MemoraThemeTokens.BorderHairline, modifier = Modifier.padding(horizontal = 16.dp))
        }
    }
}
