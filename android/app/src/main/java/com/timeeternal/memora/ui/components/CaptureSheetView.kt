package com.timeeternal.memora.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.services.engine.AiCaptureDraft
import com.timeeternal.memora.theme.MemoraThemeTokens

@Composable
fun CaptureSheetView(
    capturedTitle: String,
    capturedFileUri: String,
    captureVoiceText: String,
    voiceLiveInterim: String,
    isListeningVoice: Boolean,
    wavePhase: Float,
    captureLocalOnly: Boolean,
    captureLocation: LocationContext?,
    capturedPhotoTakenAt: String,
    capturedPhotoTakenLabel: String,
    nearbyLandmarkChoices: List<String>,
    isResolvingPoi: Boolean,
    captureSpaceId: String,
    spaces: List<SpaceItem>,
    aiDraft: AiCaptureDraft?,
    isAiAnalyzing: Boolean,
    dismissAiGhost: Boolean,
    onVoiceTextChange: (String) -> Unit,
    onToggleLocalOnly: (Boolean) -> Unit,
    onSelectSpace: (String) -> Unit,
    onPickPhoto: () -> Unit,
    onTakeCameraPhoto: () -> Unit,
    onBindCurrentGps: () -> Unit,
    onSelectLandmark: (String) -> Unit,
    onDismissGhost: () -> Unit,
    onVoicePressDown: () -> Unit,
    onVoicePressUp: () -> Unit,
    onSave: () -> Unit
) {
    val previewImg = capturedFileUri.ifEmpty { aiDraft?.remoteCoverImageUrl.orEmpty() }
    val subtitle = when {
        isAiAnalyzing -> "正在融合画面、位置与时间理解动机…"
        capturedFileUri.isNotEmpty() -> "已添加图片 · 可补充一句语音备注"
        else -> "输入文字、添加图片或长按下方说话"
    }
    val locationLabel = when {
        captureLocation == null -> "添加位置"
        isResolvingPoi -> "${captureLocation.locationName}…"
        else -> captureLocation.locationName
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(MemoraThemeTokens.BgCard)
            .verticalScroll(rememberScrollState())
            .navigationBarsPadding()
            .padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        // Grabber Pill
        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            Box(modifier = Modifier.width(38.dp).height(4.5.dp).clip(CircleShape).background(Color(0xFFDCD9D2)))
        }

        // Header
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("拾起一条记忆", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                Text(subtitle, fontSize = 12.sp, color = MemoraThemeTokens.InkMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Box(
                modifier = Modifier
                    .height(38.dp)
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.BgObsidian)
                    .clickable { onSave() }
                    .padding(horizontal = 20.dp),
                contentAlignment = Alignment.Center
            ) {
                Text("保存", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
            }
        }

        // Unified Composer Card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(MemoraThemeTokens.BgCanvas)
                .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(20.dp))
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box(modifier = Modifier.fillMaxWidth().height(92.dp)) {
                if (captureVoiceText.isEmpty()) {
                    Text(
                        text = if (aiDraft != null) "不输入将自动采用：${aiDraft.suggestedNote}" else "记下想法、停车位、取件码或餐厅推荐…",
                        fontSize = 15.sp,
                        lineHeight = 22.sp,
                        color = MemoraThemeTokens.InkMuted
                    )
                }
                BasicTextField(
                    value = captureVoiceText,
                    onValueChange = onVoiceTextChange,
                    textStyle = TextStyle(fontSize = 15.5.sp, lineHeight = 22.sp, color = MemoraThemeTokens.InkPrimary),
                    cursorBrush = SolidColor(MemoraThemeTokens.AccentMint),
                    modifier = Modifier.fillMaxWidth().height(92.dp)
                )
            }

            if (previewImg.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    AsyncImage(
                        model = previewImg,
                        contentDescription = capturedTitle,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(56.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(12.dp))
                    )
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(capturedTitle, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        val timeBadge = capturedPhotoTakenLabel.ifEmpty { capturedPhotoTakenAt }
                        if (timeBadge.isNotEmpty()) {
                            Text(
                                text = timeBadge,
                                fontSize = 11.sp,
                                color = MemoraThemeTokens.InkSecondary,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(MemoraThemeTokens.BgSubtle)
                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                        } else {
                            Text("已存沙箱 · 支持端侧中文 OCR 与多模态看图", fontSize = 11.5.sp, color = MemoraThemeTokens.InkMuted)
                        }
                    }
                }
            }

            HorizontalDivider(color = MemoraThemeTokens.BorderHairline)

            Row(
                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                ComposerChip(if (capturedFileUri.isNotEmpty()) "换一张图" else "相册选图", onPickPhoto)
                ComposerChip("拍照识别", onTakeCameraPhoto)
                Row(
                    modifier = Modifier
                        .height(32.dp)
                        .clip(CircleShape)
                        .background(if (captureLocation != null) MemoraThemeTokens.AccentMintSoft else MemoraThemeTokens.BgCard)
                        .border(0.5.dp, if (captureLocation != null) Color(0xFFB7EAE4) else MemoraThemeTokens.BorderStrong, CircleShape)
                        .clickable { if (captureLocation == null) onBindCurrentGps() }
                        .padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(if (captureLocation != null) MemoraThemeTokens.AccentMint else MemoraThemeTokens.InkMuted))
                    Text(
                        text = locationLabel,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (captureLocation != null) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.InkSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.widthIn(max = 150.dp)
                    )
                }
            }

            if (nearbyLandmarkChoices.size > 1) {
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text("地标", fontSize = 11.5.sp, color = MemoraThemeTokens.InkMuted)
                    nearbyLandmarkChoices.forEach { poi ->
                        val active = captureLocation?.locationName == poi
                        Text(
                            text = poi,
                            fontSize = 11.5.sp,
                            fontWeight = if (active) FontWeight.Bold else FontWeight.Normal,
                            color = if (active) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkSecondary,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (active) MemoraThemeTokens.BgObsidian else MemoraThemeTokens.BgCard)
                                .clickable { onSelectLandmark(poi) }
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                    }
                }
            }
        }

        // Conditional AI Insight Card
        if (isAiAnalyzing && aiDraft == null) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(MemoraThemeTokens.InsightBg)
                    .border(0.8.dp, MemoraThemeTokens.InsightBorder, RoundedCornerShape(16.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text("AI 正在理解上下文…", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.AccentViolet)
                LinearProgressIndicator(color = MemoraThemeTokens.AccentViolet, trackColor = MemoraThemeTokens.AccentVioletSoft, modifier = Modifier.fillMaxWidth().height(4.dp).clip(CircleShape))
            }
        } else if (aiDraft != null && !dismissAiGhost) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(MemoraThemeTokens.InsightBg)
                    .border(0.8.dp, MemoraThemeTokens.InsightBorder, RoundedCornerShape(16.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = aiDraft.scenarioLabel,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                        color = MemoraThemeTokens.AccentViolet,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.AccentVioletSoft)
                            .padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                    Spacer(modifier = Modifier.weight(1f))
                    Text(if (isAiAnalyzing) "分析中…" else aiDraft.sourceBadge, fontSize = 11.sp, color = MemoraThemeTokens.InkMuted)
                }
                if (isAiAnalyzing) {
                    LinearProgressIndicator(color = MemoraThemeTokens.AccentViolet, trackColor = MemoraThemeTokens.AccentVioletSoft, modifier = Modifier.fillMaxWidth().height(3.dp).clip(CircleShape))
                }
                Text(aiDraft.suggestedNote, fontSize = 12.5.sp, lineHeight = 18.sp, color = MemoraThemeTokens.InkSecondary)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (captureVoiceText.trim().isEmpty()) {
                        Box(
                            modifier = Modifier
                                .height(30.dp)
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.BgObsidian)
                                .clickable { onVoiceTextChange(aiDraft.suggestedNote) }
                                .padding(horizontal = 12.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("采纳建议", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkOnDark)
                        }
                    }
                    Box(
                        modifier = Modifier
                            .height(30.dp)
                            .clip(CircleShape)
                            .background(MemoraThemeTokens.BgCard)
                            .border(0.5.dp, MemoraThemeTokens.BorderHairline, CircleShape)
                            .clickable { onDismissGhost() }
                            .padding(horizontal = 12.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("收起", fontSize = 12.sp, color = MemoraThemeTokens.InkSecondary)
                    }
                }
            }
        }

        // Space Selector + Privacy Switch
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("归属空间", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkSecondary)
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    spaces.forEach { sp ->
                        val active = captureSpaceId == sp.spaceId || (captureSpaceId.isEmpty() && sp.spaceType != "shared")
                        Box(
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (active) MemoraThemeTokens.BgObsidian else Color(0xFFF3F1ED))
                                .clickable { onSelectSpace(sp.spaceId) }
                                .padding(horizontal = 14.dp, vertical = 7.dp)
                        ) {
                            Text(
                                text = if (sp.spaceType == "shared") "共享 · ${sp.name}" else sp.name,
                                fontSize = 12.5.sp,
                                fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
                                color = if (active) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkSecondary
                            )
                        }
                    }
                }
            }
            HorizontalDivider(color = Color(0xFFECEAE4))
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("仅存本机", fontSize = 13.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                    Text("不上传云端，不发送给外部模型", fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                }
                Switch(
                    checked = captureLocalOnly,
                    onCheckedChange = onToggleLocalOnly,
                    colors = SwitchDefaults.colors(
                        checkedThumbColor = Color.White,
                        checkedTrackColor = MemoraThemeTokens.BgObsidian,
                        uncheckedTrackColor = MemoraThemeTokens.BorderStrong
                    )
                )
            }
        }

        // Obsidian Press-and-Hold Voice Bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(54.dp)
                .clip(CircleShape)
                .background(if (isListeningVoice) Color(0xFF1E1B4B) else MemoraThemeTokens.BgObsidian)
                .pointerInput(Unit) {
                    detectTapGestures(
                        onPress = {
                            onVoicePressDown()
                            tryAwaitRelease()
                            onVoicePressUp()
                        }
                    )
                },
            horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically
        ) {
            FluidPlasmaOrb(
                orbState = if (isListeningVoice) "save" else "idle",
                orbSize = 42.dp,
                darkBackdrop = true
            )
            if (isListeningVoice) {
                SiriVoiceWaveIndicator(wavePhase = wavePhase, intent = "save")
                Text(
                    text = voiceLiveInterim.ifEmpty { "松开填入备注…" },
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    color = MemoraThemeTokens.InkOnDark,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 180.dp)
                )
            } else {
                Text("按住说话 · 松开即填入", fontSize = 14.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkOnDark)
            }
        }
    }
}

@Composable
private fun ComposerChip(label: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .height(32.dp)
            .clip(CircleShape)
            .background(MemoraThemeTokens.BgCard)
            .border(0.5.dp, MemoraThemeTokens.BorderStrong, CircleShape)
            .clickable { onClick() }
            .padding(horizontal = 13.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(label, fontSize = 12.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
    }
}
