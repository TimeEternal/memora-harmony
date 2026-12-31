package com.timeeternal.memora.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.services.engine.TemporalResolver
import com.timeeternal.memora.services.engine.TextSearchToolkit
import com.timeeternal.memora.services.platform.GeoNavigationHelper
import com.timeeternal.memora.services.platform.NativeKitsService
import com.timeeternal.memora.services.storage.LocalMemoryRepository
import com.timeeternal.memora.services.storage.RepoSnapshot
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.theme.parseHexColor
import com.timeeternal.memora.ui.components.MemoryPhotoImage
import com.timeeternal.memora.ui.components.buildHighlightedText
import com.timeeternal.memora.utils.MemoryFormatters
import kotlinx.coroutines.delay
import java.time.Instant
import java.time.ZoneId

private sealed interface DetailModal {
    data object Reminder : DetailModal
    data object NavChooser : DetailModal
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MemoryDetailScreen(
    memoryId: String,
    recallQuery: String,
    recallPeerIds: List<String>,
    pushTitle: String,
    pushBody: String,
    snapshot: RepoSnapshot,
    onBack: () -> Unit,
    onOpenMemory: (String) -> Unit
) {
    val context = LocalContext.current
    val repo = LocalMemoryRepository.instance
    val card = snapshot.getMemoryById(memoryId)

    LaunchedEffect(memoryId) {
        repo.recordMemoryOpen(memoryId)
    }

    if (card == null) {
        Box(modifier = Modifier.fillMaxSize().background(MemoraThemeTokens.BgCanvas), contentAlignment = Alignment.Center) {
            Text("该记忆已删除", fontSize = 15.sp, color = MemoraThemeTokens.InkSecondary)
        }
        return
    }

    var showOcrEvidence by remember(memoryId) {
        mutableStateOf(
            recallQuery.isNotEmpty() && TextSearchToolkit.findMatchSpans(card.ocrText, recallQuery).isNotEmpty()
        )
    }
    var activeModal by remember { mutableStateOf<DetailModal?>(null) }
    var showDatePicker by remember { mutableStateOf(false) }
    var showDeleteDialog by remember { mutableStateOf(false) }
    var showZoomViewer by remember { mutableStateOf(false) }
    var activeThreadTab by remember { mutableStateOf("latest") }
    var toastMsg by remember { mutableStateOf("") }

    LaunchedEffect(toastMsg) {
        if (toastMsg.isNotEmpty()) {
            delay(2000L)
            toastMsg = ""
        }
    }

    val reminderLabel = remember(card.syncVersion) {
        TemporalResolver.formatDynamicUrgencyBadge(card) ?: card.urgencyBadge ?: "尚未设置"
    }

    val relatedCards = remember(snapshot.version, card.memoryId) {
        val seen = mutableSetOf(card.memoryId)
        val out = mutableListOf<MemoryCard>()
        card.relatedMemoryIds.orEmpty().forEach { id ->
            val rel = snapshot.getMemoryById(id)
            if (rel != null && rel.lifecycle != "deleted" && seen.add(id)) out.add(rel)
        }
        card.location?.let { loc ->
            repo.findNearbyMemories(loc.latitude, loc.longitude, loc.businessDistrict, card.memoryId).forEach { rel ->
                if (seen.add(rel.memoryId)) out.add(rel)
            }
        }
        out
    }
    val peerCards = remember(snapshot.version, recallPeerIds) {
        recallPeerIds.mapNotNull { snapshot.getMemoryById(it) }.filter { it.memoryId != card.memoryId }
    }

    fun executeAction(label: String) {
        when {
            label.contains("导航") -> activeModal = DetailModal.NavChooser
            label.contains("预约") || label.contains("拨号") -> {
                val phone = card.aiFields?.phoneNumber.orEmpty()
                if (phone.isEmpty()) toastMsg = "未识别到可拨打的预约电话"
                else NativeKitsService.dialPhone(context, phone)
            }
            label.contains("复制") -> {
                val text = when {
                    !card.aiFields?.pickupOrVoucherCode.isNullOrEmpty() -> card.aiFields!!.pickupOrVoucherCode!!
                    label.contains("摘要") -> "${card.title}\n${card.userNote}"
                    else -> card.title
                }
                NativeKitsService.copyToClipboard(context, text)
                toastMsg = "已复制：$text"
            }
            label.contains("提醒") -> activeModal = DetailModal.Reminder
            label.contains("完成") || label.contains("归档") -> {
                repo.archiveMemory(card.memoryId)
                toastMsg = "已归档留底"
                onBack()
            }
            else -> activeModal = DetailModal.Reminder
        }
    }

    Box(modifier = Modifier.fillMaxSize().background(MemoraThemeTokens.BgCanvas)) {
        Column(modifier = Modifier.fillMaxSize()) {
            Column(modifier = Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                // Hero Image / Typography Banner
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(if (MemoryFormatters.hasCardPhoto(card)) 270.dp else 190.dp)
                        .background(parseHexColor(card.heroBgHex, MemoraThemeTokens.BgObsidian))
                        .clickable { if (MemoryFormatters.hasCardPhoto(card)) showZoomViewer = true }
                ) {
                    if (MemoryFormatters.hasCardPhoto(card)) {
                        MemoryPhotoImage(card = card, modifier = Modifier.fillMaxSize())
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(100.dp)
                                .background(Brush.verticalGradient(listOf(Color(0x8012131A), Color.Transparent)))
                        )
                    } else {
                        Column(
                            modifier = Modifier.fillMaxSize().padding(24.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text(
                                text = card.heroHeadline,
                                style = MemoraThemeTokens.tabularStyle(28.sp, parseHexColor(card.heroAccentHex, MemoraThemeTokens.InkPrimary), FontWeight.Bold)
                            )
                            Text(card.heroSubline, fontSize = 13.5.sp, color = MemoraThemeTokens.InkSecondary)
                        }
                    }

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .statusBarsPadding()
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(42.dp)
                                .clip(CircleShape)
                                .background(Color(0x9912131A))
                                .clickable { onBack() },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回", tint = Color.White, modifier = Modifier.size(20.dp))
                        }
                        Spacer(modifier = Modifier.weight(1f))
                        Box(
                            modifier = Modifier
                                .size(42.dp)
                                .clip(CircleShape)
                                .background(Color(0x9912131A))
                                .clickable { showDeleteDialog = true },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Rounded.DeleteOutline, contentDescription = "删除", tint = Color.White, modifier = Modifier.size(20.dp))
                        }
                    }

                    if (!card.imageSourceLabel.isNullOrEmpty() && MemoryFormatters.hasCardPhoto(card)) {
                        Text(
                            text = card.imageSourceLabel,
                            fontSize = 11.sp,
                            color = Color.White,
                            modifier = Modifier
                                .align(Alignment.BottomEnd)
                                .padding(12.dp)
                                .clip(CircleShape)
                                .background(Color(0xA612131A))
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                    }
                }

                Column(
                    modifier = Modifier.fillMaxWidth().padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    if (pushTitle.isNotEmpty()) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(14.dp))
                                .background(MemoraThemeTokens.AccentMintSoft)
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Text(pushTitle, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.MintText)
                            if (pushBody.isNotEmpty()) Text(pushBody, fontSize = 12.sp, color = MemoraThemeTokens.InkSecondary)
                        }
                    }

                    // Badges
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = if (card.privacy == "local_only") "仅存本机" else card.spaceName,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            color = if (card.isSharedSpace) MemoraThemeTokens.MintText else MemoraThemeTokens.InkPrimary,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (card.isSharedSpace) MemoraThemeTokens.AccentMintSoft else MemoraThemeTokens.BgSubtle)
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                        if (!card.motivationTag.isNullOrEmpty()) {
                            Text(
                                card.motivationTag,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                color = MemoraThemeTokens.AccentViolet,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(MemoraThemeTokens.AccentVioletSoft)
                                    .padding(horizontal = 10.dp, vertical = 4.dp)
                            )
                        }
                        if (!card.urgencyBadge.isNullOrEmpty()) {
                            Text(
                                card.urgencyBadge,
                                style = MemoraThemeTokens.tabularStyle(12.sp, MemoraThemeTokens.CoralText, FontWeight.Bold),
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(MemoraThemeTokens.AccentCoralSoft)
                                    .padding(horizontal = 10.dp, vertical = 4.dp)
                            )
                        }
                    }

                    Text(card.title, fontSize = 21.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary, lineHeight = 28.sp)
                    Text(card.userNote, fontSize = 14.5.sp, color = MemoraThemeTokens.InkSecondary, lineHeight = 22.sp)

                    // Key extracted credentials
                    val code = card.aiFields?.pickupOrVoucherCode
                    val amount = card.aiFields?.amountPaid
                    val phone = card.aiFields?.phoneNumber
                    if (!code.isNullOrEmpty() || !amount.isNullOrEmpty() || !phone.isNullOrEmpty()) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(MemoraThemeTokens.BgCard)
                                .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(16.dp))
                                .padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            if (!code.isNullOrEmpty()) {
                                KeyValueActionRow("凭证 / 取件码", code, "复制") {
                                    NativeKitsService.copyToClipboard(context, code)
                                    toastMsg = "已复制：$code"
                                }
                            }
                            if (!amount.isNullOrEmpty()) KeyValueActionRow("实付金额", amount, null) {}
                            if (!phone.isNullOrEmpty()) {
                                KeyValueActionRow("预约电话", phone, "拨打") {
                                    NativeKitsService.dialPhone(context, phone)
                                }
                            }
                        }
                    }

                    // Reminder Card
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(MemoraThemeTokens.BgCard)
                            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(16.dp))
                            .clickable { activeModal = DetailModal.Reminder }
                            .padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Icon(Icons.Rounded.Schedule, contentDescription = null, tint = MemoraThemeTokens.AccentCoral, modifier = Modifier.size(22.dp))
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text("提醒时间", fontSize = 13.sp, color = MemoraThemeTokens.InkMuted)
                            Text(reminderLabel, style = MemoraThemeTokens.tabularStyle(14.5.sp, MemoraThemeTokens.InkPrimary, FontWeight.Bold))
                        }
                        Text("调整 ›", fontSize = 13.sp, color = MemoraThemeTokens.InkSecondary)
                    }

                    // Location & Geofence Card
                    if (card.location != null) {
                        val loc = card.location
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(MemoraThemeTokens.BgCard)
                                .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(16.dp))
                                .padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = MemoraThemeTokens.AccentMint, modifier = Modifier.size(22.dp))
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(loc.locationName, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                                    Text(
                                        "${loc.businessDistrict} · ${MemoryFormatters.getLocationSourceLabel(loc)}",
                                        fontSize = 12.sp,
                                        color = MemoraThemeTokens.InkMuted
                                    )
                                }
                                Box(
                                    modifier = Modifier
                                        .height(34.dp)
                                        .clip(CircleShape)
                                        .background(MemoraThemeTokens.InkPrimary)
                                        .clickable { activeModal = DetailModal.NavChooser }
                                        .padding(horizontal = 12.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("导航", fontSize = 12.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkOnDark)
                                }
                            }
                            HorizontalDivider(color = MemoraThemeTokens.BorderHairline)
                            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text("到达附近主动提醒", fontSize = 13.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                                    Text("围栏半径 ${loc.geofenceRadiusMeters}m", style = MemoraThemeTokens.tabularStyle(11.5.sp, MemoraThemeTokens.InkMuted))
                                }
                                Switch(
                                    checked = loc.geofenceEnabled,
                                    onCheckedChange = {
                                        val on = repo.toggleGeofence(card.memoryId)
                                        toastMsg = if (on) "已开启：到达附近自动提醒你" else "已关闭该记忆的地理围栏"
                                    },
                                    colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = MemoraThemeTokens.AccentMint)
                                )
                            }
                        }
                    }

                    // Notice Thread History
                    if (!card.previousNoticeSummary.isNullOrEmpty()) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(MemoraThemeTokens.BgCard)
                                .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(16.dp))
                                .padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                listOf("latest" to "最新通知", "old" to "历史旧版本").forEach { (k, label) ->
                                    val active = activeThreadTab == k
                                    Text(
                                        label,
                                        fontSize = 12.sp,
                                        fontWeight = if (active) FontWeight.Bold else FontWeight.Normal,
                                        color = if (active) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkSecondary,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.BgSubtle)
                                            .clickable { activeThreadTab = k }
                                            .padding(horizontal = 12.dp, vertical = 5.dp)
                                    )
                                }
                            }
                            Text(
                                if (activeThreadTab == "latest") card.ocrText else card.previousNoticeSummary,
                                fontSize = 13.sp,
                                lineHeight = 20.sp,
                                color = MemoraThemeTokens.InkSecondary
                            )
                        }
                    }

                    // Expandable OCR Evidence with Highlighted Query Spans
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(MemoraThemeTokens.BgCard)
                            .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(16.dp))
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable { showOcrEvidence = !showOcrEvidence },
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("识别原文与核对 (OCR)", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                            Spacer(modifier = Modifier.weight(1f))
                            Text(if (showOcrEvidence) "收起" else "展开", fontSize = 12.5.sp, color = MemoraThemeTokens.InkSecondary)
                        }
                        if (showOcrEvidence) {
                            Text(
                                text = buildHighlightedText(card.ocrText.ifEmpty { "暂无 OCR 原文" }, recallQuery, MemoraThemeTokens.InkSecondary),
                                fontSize = 13.sp,
                                lineHeight = 20.sp
                            )
                        }
                    }

                    // Related Memories & Recall Peers
                    val extras = (relatedCards + peerCards).distinctBy { it.memoryId }
                    if (extras.isNotEmpty()) {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("关联记忆与附近线索", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                            extras.forEach { rel ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(14.dp))
                                        .background(MemoraThemeTokens.BgCard)
                                        .border(0.5.dp, MemoraThemeTokens.BorderHairline, RoundedCornerShape(14.dp))
                                        .clickable { onOpenMemory(rel.memoryId) }
                                        .padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Text(rel.title, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                    Text("查看 ›", fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                                }
                            }
                        }
                    }
                    Spacer(modifier = Modifier.height(12.dp))
                }
            }

            // Sticky Bottom Action Dock
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(MemoraThemeTokens.BgCard)
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(48.dp)
                        .clip(CircleShape)
                        .background(MemoraThemeTokens.BgSubtle)
                        .clickable { executeAction(card.secondaryActionLabel) },
                    contentAlignment = Alignment.Center
                ) {
                    Text(card.secondaryActionLabel, fontSize = 14.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                }
                Box(
                    modifier = Modifier
                        .weight(1.4f)
                        .height(48.dp)
                        .clip(CircleShape)
                        .background(MemoraThemeTokens.BgObsidian)
                        .clickable { executeAction(card.primaryActionLabel) },
                    contentAlignment = Alignment.Center
                ) {
                    Text(card.primaryActionLabel, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
                }
            }
        }

        AnimatedVisibility(
            visible = toastMsg.isNotEmpty(),
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 60.dp)
        ) {
            Text(
                toastMsg,
                fontSize = 12.5.sp,
                color = MemoraThemeTokens.InkOnDark,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Color(0xE012131A))
                    .padding(horizontal = 16.dp, vertical = 8.dp)
            )
        }
    }

    // Bottom Sheets
    val modal = activeModal
    if (modal != null) {
        ModalBottomSheet(
            onDismissRequest = { activeModal = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = MemoraThemeTokens.BgCard,
            dragHandle = null
        ) {
            when (modal) {
                DetailModal.Reminder -> Column(
                    modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(24.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text("设置提醒时间", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                    listOf("半小时后", "2小时后", "今天 19:00", "明天 09:00", "后天 09:00", "下周一 10:00", "3个月后").forEach { preset ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(MemoraThemeTokens.BgCanvas)
                                .clickable {
                                    val label = repo.updateReminder(card.memoryId, preset)
                                    activeModal = null
                                    toastMsg = "已设提醒：$label"
                                }
                                .padding(horizontal = 14.dp, vertical = 12.dp)
                        ) {
                            Text(preset, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(44.dp)
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.BgSubtle)
                                .clickable {
                                    activeModal = null
                                    showDatePicker = true
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text("自选日期", fontSize = 13.5.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                        }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(44.dp)
                                .clip(CircleShape)
                                .background(MemoraThemeTokens.InkPrimary)
                                .clickable {
                                    activeModal = null
                                    NativeKitsService.insertCalendarEvent(context, card.title, card.userNote, card.location?.locationName, card.eventAt)
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Text("写入系统日历", fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkOnDark)
                        }
                    }
                }

                DetailModal.NavChooser -> {
                    val apps = remember { GeoNavigationHelper.getAvailableMapApps(context) }
                    Column(
                        modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(24.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text("选择地图导航", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                        val dest = card.location?.locationName ?: card.title
                        apps.forEach { app ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(MemoraThemeTokens.BgCanvas)
                                    .clickable {
                                        activeModal = null
                                        val ok = GeoNavigationHelper.openMapApp(context, app.id, dest, card.location?.latitude, card.location?.longitude)
                                        if (!ok) {
                                            NativeKitsService.copyToClipboard(context, card.location?.fullAddress ?: dest)
                                            toastMsg = "未检测到${app.name}，已复制地址"
                                        }
                                    }
                                    .padding(horizontal = 14.dp, vertical = 12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(if (app.installed) "${app.name} · 已安装" else app.name, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
                                    Text(app.subtitle, fontSize = 12.sp, color = MemoraThemeTokens.InkMuted)
                                }
                                Text("前往 ›", fontSize = 12.5.sp, color = MemoraThemeTokens.InkSecondary)
                            }
                        }
                    }
                }
            }
        }
    }

    if (showDatePicker) {
        val state = rememberDatePickerState(initialSelectedDateMillis = System.currentTimeMillis() + 86400_000L)
        DatePickerDialog(
            onDismissRequest = { showDatePicker = false },
            confirmButton = {
                TextButton(onClick = {
                    val millis = state.selectedDateMillis
                    showDatePicker = false
                    if (millis != null) {
                        val date = Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()).toLocalDate()
                        val label = repo.updateReminder(card.memoryId, "${date.year}-${date.monthValue}-${date.dayOfMonth} 09:00")
                        toastMsg = "已设提醒：$label"
                    }
                }) { Text("确定") }
            },
            dismissButton = {
                TextButton(onClick = { showDatePicker = false }) { Text("取消") }
            }
        ) { DatePicker(state = state) }
    }

    if (showDeleteDialog) {
        AlertDialog(
            onDismissRequest = { showDeleteDialog = false },
            title = { Text("确定要删除这条记忆吗？") },
            text = { Text("删除后将从首页和搜索结果中移除；如果只是已办结，建议用底部「标记完成」归档留底。") },
            confirmButton = {
                TextButton(onClick = {
                    showDeleteDialog = false
                    repo.deleteMemory(card.memoryId)
                    onBack()
                }) { Text("确认删除", color = MemoraThemeTokens.AccentCoral) }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteDialog = false }) { Text("取消") }
            }
        )
    }

    if (showZoomViewer) {
        var scale by remember { mutableFloatStateOf(1f) }
        var ox by remember { mutableFloatStateOf(0f) }
        var oy by remember { mutableFloatStateOf(0f) }
        Dialog(onDismissRequest = { showZoomViewer = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black)
                    .pointerInput(Unit) {
                        detectTransformGestures { _, pan, zoom, _ ->
                            scale = (scale * zoom).coerceIn(1f, 4f)
                            if (scale > 1f) { ox += pan.x; oy += pan.y } else { ox = 0f; oy = 0f }
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                MemoryPhotoImage(
                    card = card,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer {
                            scaleX = scale; scaleY = scale
                            translationX = ox; translationY = oy
                        }
                )
                Box(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .statusBarsPadding()
                        .padding(16.dp)
                        .size(42.dp)
                        .clip(CircleShape)
                        .background(Color(0x99000000))
                        .clickable { showZoomViewer = false },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = Color.White)
                }
            }
        }
    }
}

@Composable
private fun KeyValueActionRow(label: String, value: String, actionLabel: String?, onAction: () -> Unit) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(modifier = Modifier.weight(1f)) {
            Text(label, fontSize = 11.5.sp, color = MemoraThemeTokens.InkMuted)
            Text(value, style = MemoraThemeTokens.tabularStyle(15.sp, MemoraThemeTokens.InkPrimary, FontWeight.Bold))
        }
        if (actionLabel != null) {
            Box(
                modifier = Modifier
                    .height(32.dp)
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.BgSubtle)
                    .clickable { onAction() }
                    .padding(horizontal = 12.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(actionLabel, fontSize = 12.sp, fontWeight = FontWeight.Medium, color = MemoraThemeTokens.InkPrimary)
            }
        }
    }
}
