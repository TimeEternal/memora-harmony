package com.timeeternal.memora.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.services.engine.SmartSearchAnswer
import com.timeeternal.memora.services.engine.TextSearchToolkit
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.utils.CardHeroModel
import com.timeeternal.memora.utils.MemoryFormatters

fun buildHighlightedText(text: String, query: String, baseColor: Color): AnnotatedString {
    val segs = TextSearchToolkit.splitHighlightSegments(text, query)
    return buildAnnotatedString {
        segs.forEach { seg ->
            val start = length
            append(seg.text)
            addStyle(
                SpanStyle(
                    color = if (seg.highlighted) MemoraThemeTokens.AccentCoral else baseColor,
                    fontWeight = if (seg.highlighted) FontWeight.Bold else FontWeight.Normal
                ),
                start = start,
                end = length
            )
        }
    }
}

@Composable
private fun SheetGrabber() {
    Box(modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp), contentAlignment = Alignment.Center) {
        Box(modifier = Modifier.width(38.dp).height(4.5.dp).clip(CircleShape).background(Color(0xFFDCD9D2)))
    }
}

@Composable
fun RankedRecallModal(
    recallQueryText: String,
    recallResult: SmartSearchAnswer?,
    onSelectCard: (MemoryCard, List<String>) -> Unit,
    onSwitchToSave: (String) -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(MemoraThemeTokens.BgCard)
            .verticalScroll(rememberScrollState())
            .navigationBarsPadding()
            .padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        SheetGrabber()
        if (recallResult != null && recallResult.candidates.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        "AI 动机召回",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = MemoraThemeTokens.AccentViolet,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.AccentVioletSoft)
                            .padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                    Text(
                        "“$recallQueryText”",
                        fontSize = 12.sp,
                        color = MemoraThemeTokens.InkMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        "其实是想存 ›",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = MemoraThemeTokens.InkPrimary,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.BgSubtle)
                            .clickable { onSwitchToSave(recallQueryText) }
                            .padding(horizontal = 9.dp, vertical = 4.dp)
                    )
                }
                Text(recallResult.headline, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                Text(recallResult.detail, fontSize = 12.5.sp, lineHeight = 18.sp, color = MemoraThemeTokens.InkSecondary)
            }

            // #1 Hero Match
            val top = recallResult.candidates.first()
            val topPres = remember(top.card) { MemoryFormatters.resolvePresentation(top.card) }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(MemoraThemeTokens.BgCanvas)
                    .border(1.dp, MemoraThemeTokens.BorderStrong, RoundedCornerShape(16.dp))
                    .clickable {
                        val peers = recallResult.candidates.drop(1).take(4).map { it.card.memoryId }
                        onSelectCard(top.card, peers)
                    }
            ) {
                Box(modifier = Modifier.fillMaxWidth()) {
                    when (val hero = topPres.hero) {
                        CardHeroModel.Photo -> MemoryPhotoImage(
                            card = top.card,
                            modifier = Modifier.fillMaxWidth().height(180.dp)
                        )

                        is CardHeroModel.TextHero -> Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(156.dp)
                                .background(topPres.bgTopColor),
                            verticalArrangement = Arrangement.Center,
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text(hero.headline, fontSize = 24.sp, fontWeight = FontWeight.Bold, color = topPres.accentColor)
                            Text(hero.subline, fontSize = 12.sp, color = MemoraThemeTokens.InkSecondary)
                        }
                    }
                    Text(
                        "最相关 · 匹配度 ${top.matchPercent}%",
                        style = MemoraThemeTokens.tabularStyle(11.sp, MemoraThemeTokens.InkOnDark, FontWeight.Bold),
                        modifier = Modifier
                            .padding(10.dp)
                            .clip(CircleShape)
                            .background(Color(0xCC141414))
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                }
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(top.card.title, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        if (top.accessibleMatchLabel.isNotEmpty()) {
                            Text(
                                top.accessibleMatchLabel,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                color = MemoraThemeTokens.MintText,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(MemoraThemeTokens.AccentMintSoft)
                                    .padding(horizontal = 7.dp, vertical = 2.dp)
                            )
                        }
                    }
                    Text(
                        text = buildHighlightedText(top.matchedExcerpt.ifEmpty { top.card.userNote }, recallQueryText, MemoraThemeTokens.InkSecondary),
                        fontSize = 13.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }

            if (recallResult.candidates.size > 1) {
                Text("其他可能相关的记忆（按相关度排序）", fontSize = 12.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkMuted)
                recallResult.candidates.drop(1).forEach { cand ->
                    val candPres = remember(cand.card) { MemoryFormatters.resolvePresentation(cand.card) }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(MemoraThemeTokens.BgCanvas)
                            .clickable {
                                val peers = recallResult.candidates.filter { it.card.memoryId != cand.card.memoryId }.take(4).map { it.card.memoryId }
                                onSelectCard(cand.card, peers)
                            }
                            .padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        if (candPres.hasPhoto) {
                            MemoryPhotoImage(card = cand.card, cornerRadius = 10.dp, modifier = Modifier.size(50.dp))
                        } else {
                            Box(
                                modifier = Modifier
                                    .size(50.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(candPres.bgTopColor)
                                    .border(0.5.dp, Color(0x14000000), RoundedCornerShape(10.dp)),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(candPres.badgeTitle, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = candPres.accentColor)
                            }
                        }
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(cand.card.title, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                text = buildHighlightedText(cand.matchedExcerpt.ifEmpty { cand.card.location?.locationName ?: cand.card.userNote }, recallQueryText, MemoraThemeTokens.InkMuted),
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            if (cand.accessibleMatchLabel.isNotEmpty()) {
                                Text(
                                    cand.accessibleMatchLabel,
                                    fontSize = 11.sp,
                                    color = MemoraThemeTokens.AccentViolet
                                )
                            }
                        }
                        Text(
                            "${cand.matchPercent}%",
                            style = MemoraThemeTokens.tabularStyle(11.5.sp, MemoraThemeTokens.MintText, FontWeight.Bold),
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.AccentMintSoft)
                                .padding(horizontal = 8.dp, vertical = 3.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun CreateJoinSpaceModal(
    activeTab: String,
    newSpaceName: String,
    joinCode: String,
    onTabChange: (String) -> Unit,
    onNameChange: (String) -> Unit,
    onCodeChange: (String) -> Unit,
    onCreate: () -> Unit,
    onJoin: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(MemoraThemeTokens.BgCard)
            .navigationBarsPadding()
            .padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        SheetGrabber()
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("create" to "新建共享空间", "join" to "邀请码加入").forEach { (key, label) ->
                val active = activeTab == key
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(40.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.BgSubtle)
                        .clickable { onTabChange(key) },
                    contentAlignment = Alignment.Center
                ) {
                    Text(label, fontSize = 13.5.sp, fontWeight = FontWeight.Medium, color = if (active) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkSecondary)
                }
            }
        }

        if (activeTab == "create") {
            Text("和家人、伴侣或朋友共用一个空间，截图与地点自动同步。", fontSize = 13.sp, color = MemoraThemeTokens.InkSecondary)
            ModalInputField(newSpaceName, onNameChange, "空间名称，如：周末探店 / 云南旅行 / 装修灵感")
            PrimaryModalButton("创建并复制邀请码", MemoraThemeTokens.InkPrimary, onCreate)
        } else {
            Text("输入朋友分享给你的 8 位空间邀请码即可加入协作。", fontSize = 13.sp, color = MemoraThemeTokens.InkSecondary)
            ModalInputField(joinCode, onCodeChange, "输入邀请码（如 MEMORA88）")
            PrimaryModalButton("立即加入空间", MemoraThemeTokens.InkPrimary, onJoin)
        }
    }
}

@Composable
fun AccountLoginModal(
    isLoggedIn: Boolean,
    serverConfigured: Boolean,
    smsPhone: String,
    smsCode: String,
    smsCooldown: Int,
    isSendingSms: Boolean,
    isVerifyingSms: Boolean,
    onPhoneChange: (String) -> Unit,
    onCodeChange: (String) -> Unit,
    onSendSms: () -> Unit,
    onVerifySms: () -> Unit,
    onSignOut: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(MemoraThemeTokens.BgCard)
            .navigationBarsPadding()
            .padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        SheetGrabber()
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(if (isLoggedIn) "已连接拾忆云端服务" else "登录拾忆云同步", fontSize = 18.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
            Text(
                when {
                    isLoggedIn -> "已开启多端云同步与共享空间协作"
                    !serverConfigured -> "当前未配置 MEMORA_SERVER_BASE_URL，默认以完整本机离线模式运行"
                    else -> "开启多端云同步、共享空间协作与位置主动提醒"
                },
                fontSize = 12.5.sp,
                color = MemoraThemeTokens.InkMuted
            )
        }

        if (isLoggedIn) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(46.dp)
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.AccentCoralSoft)
                    .clickable { onSignOut() },
                contentAlignment = Alignment.Center
            ) {
                Text("退出云端登录（保留本机记忆）", fontSize = 14.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.CoralText)
            }
        } else {
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                HorizontalDivider(modifier = Modifier.weight(1f), color = MemoraThemeTokens.BorderHairline)
                Text("手机号验证码登录", fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                HorizontalDivider(modifier = Modifier.weight(1f), color = MemoraThemeTokens.BorderHairline)
            }
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                ModalInputField(smsPhone, onPhoneChange, "手机号如 +8613800138000", Modifier.weight(1f))
                val enabled = smsCooldown == 0 && !isSendingSms
                Box(
                    modifier = Modifier
                        .height(44.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (enabled) MemoraThemeTokens.BgCard else MemoraThemeTokens.BgDisabled)
                        .border(1.dp, if (enabled) MemoraThemeTokens.BorderStrong else MemoraThemeTokens.BgDisabled, RoundedCornerShape(12.dp))
                        .clickable(enabled = enabled) { onSendSms() }
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = when {
                            isSendingSms -> "发送中…"
                            smsCooldown > 0 -> "${smsCooldown}s"
                            else -> "发验证码"
                        },
                        style = MemoraThemeTokens.tabularStyle(12.5.sp, if (enabled) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.InkDisabled)
                    )
                }
            }
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                ModalInputField(smsCode, onCodeChange, "输入 6 位验证码", Modifier.weight(1f))
                Box(
                    modifier = Modifier
                        .height(44.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (!isVerifyingSms) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.InkDisabled)
                        .clickable(enabled = !isVerifyingSms) { onVerifySms() }
                        .padding(horizontal = 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(if (isVerifyingSms) "登录中…" else "验证登录", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkOnDark)
                }
            }
        }
    }
}

@Composable
fun ByokConfigModal(
    baseUrl: String,
    modelName: String,
    apiKey: String,
    onBaseUrlChange: (String) -> Unit,
    onModelChange: (String) -> Unit,
    onKeyChange: (String) -> Unit,
    onSave: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(MemoraThemeTokens.BgCard)
            .navigationBarsPadding()
            .padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        SheetGrabber()
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("自带 AI 密钥 (BYOK)", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
            Text("密钥经 Android Keystore AES-256-GCM 加密存在本机，端侧直连模型，永不经过拾忆服务器。", fontSize = 12.sp, lineHeight = 17.sp, color = MemoraThemeTokens.InkMuted)
        }
        ModalInputField(baseUrl, onBaseUrlChange, "HTTPS 接口地址（魔搭 / 智谱 / OpenRouter）")
        ModalInputField(modelName, onModelChange, "多模态模型 ID")
        ModalInputField(apiKey, onKeyChange, "输入你的 API Key（加密存储，不回显）", isPassword = true)
        Spacer(modifier = Modifier.height(2.dp))
        PrimaryModalButton("加密保存到本机", MemoraThemeTokens.InkPrimary, onSave)
    }
}

@Composable
private fun ModalInputField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    isPassword: Boolean = false
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(44.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(MemoraThemeTokens.BgCanvas)
            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(12.dp))
            .padding(horizontal = 12.dp),
        contentAlignment = Alignment.CenterStart
    ) {
        if (value.isEmpty()) {
            Text(placeholder, fontSize = 13.5.sp, color = MemoraThemeTokens.InkMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            singleLine = true,
            textStyle = TextStyle(fontSize = 14.sp, color = MemoraThemeTokens.InkPrimary),
            cursorBrush = SolidColor(MemoraThemeTokens.AccentMint),
            visualTransformation = if (isPassword) PasswordVisualTransformation() else VisualTransformation.None,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
private fun PrimaryModalButton(label: String, bg: Color, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(46.dp)
            .clip(CircleShape)
            .background(bg)
            .clickable { onClick() },
        contentAlignment = Alignment.Center
    ) {
        Text(label, fontSize = 14.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkOnDark)
    }
}
