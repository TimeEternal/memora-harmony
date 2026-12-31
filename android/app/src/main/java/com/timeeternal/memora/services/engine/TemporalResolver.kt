package com.timeeternal.memora.services.engine

import com.timeeternal.memora.model.MemoryCard
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.ceil

data class ResolvedTemporalEvent(
    val eventAt: String? = null,
    val remindAt: String? = null,
    val expireArchiveAt: String? = null,
    val rawPhrase: String? = null,
    val hasExplicitTime: Boolean = false,
    val isRelativeResolved: Boolean = false
)

private data class TimeOfDayInfo(val hour: Int, val minute: Int, val explicit: Boolean)

private val WEEKDAY_LABELS = listOf("周日", "周一", "周二", "周三", "周四", "周五", "周六")

/**
 * Resolves Chinese relative and explicit date/time phrases into concrete ISO-8601
 * local timestamps using java.time — 1:1 parity with HarmonyOS TemporalResolver.ets.
 */
object TemporalResolver {
    private val ISO_FMT = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ssXXX")

    private fun pad2(n: Int): String = if (n < 10) "0$n" else "$n"

    private fun formatIso(zdt: ZonedDateTime): String = zdt.format(ISO_FMT)

    private fun parseIsoMs(iso: String): Long? =
        runCatching { OffsetDateTime.parse(iso).toInstant().toEpochMilli() }.getOrNull()
            ?: runCatching { Instant.parse(iso).toEpochMilli() }.getOrNull()

    private fun parseChineseNumber(raw: String): Int {
        val t = raw.trim()
        if (t.matches(Regex("^\\d+$"))) return t.toIntOrNull() ?: 0
        val map = mapOf(
            '零' to 0, '一' to 1, '二' to 2, '两' to 2, '三' to 3, '四' to 4,
            '五' to 5, '六' to 6, '七' to 7, '八' to 8, '九' to 9, '十' to 10
        )
        return when {
            t.length == 1 -> map[t[0]] ?: 0
            t.startsWith("十") && t.length == 2 -> 10 + (map[t[1]] ?: 0)
            t.endsWith("十") && t.length == 2 -> (map[t[0]] ?: 0) * 10
            t.length == 3 && t[1] == '十' -> (map[t[0]] ?: 0) * 10 + (map[t[2]] ?: 0)
            else -> 0
        }
    }

    private fun weekdayCharToJsIndex(ch: Char): Int = when (ch) {
        '一' -> 1; '二' -> 2; '三' -> 3; '四' -> 4; '五' -> 5; '六' -> 6; '日', '天' -> 0
        else -> -1
    }

    private fun dayOfWeekToJsIndex(dow: DayOfWeek): Int = if (dow == DayOfWeek.SUNDAY) 0 else dow.value

    private fun extractTimeOfDay(text: String): TimeOfDayInfo? {
        Regex("(\\d{1,2})\\s*[:：]\\s*(\\d{2})").find(text)?.let { m ->
            val h = m.groupValues[1].toIntOrNull() ?: -1
            val min = m.groupValues[2].toIntOrNull() ?: -1
            if (h in 0..23 && min in 0..59) return TimeOfDayInfo(h, min, true)
        }
        Regex("(上午|早上|今早|明早|中午|下午|傍晚|晚上|今晚|明晚)?\\s*([0-9一二两三四五六七八九十]{1,3})\\s*点\\s*(半|(\\d{1,2})\\s*分?)?").find(text)?.let { m ->
            val period = m.groupValues[1]
            var h = parseChineseNumber(m.groupValues[2])
            val min = when {
                m.groupValues[3] == "半" -> 30
                m.groupValues[4].isNotEmpty() -> m.groupValues[4].toIntOrNull() ?: 0
                else -> 0
            }
            if (period in listOf("下午", "傍晚", "晚上", "今晚", "明晚") && h in 1..11) h += 12
            else if (period == "中午" && h in 1..2) h += 12
            if (h in 0..23 && min in 0..59) return TimeOfDayInfo(h, min, true)
        }
        return when {
            listOf("今晚", "明晚", "晚上", "傍晚").any { text.contains(it) } -> TimeOfDayInfo(19, 0, false)
            listOf("今早", "明早", "早上", "上午").any { text.contains(it) } -> TimeOfDayInfo(9, 0, false)
            text.contains("中午") -> TimeOfDayInfo(12, 0, false)
            text.contains("下午") -> TimeOfDayInfo(14, 0, false)
            else -> null
        }
    }

    private fun computeAdvanceRemindAt(
        eventDate: ZonedDateTime,
        advanceDays: Int,
        explicitTime: TimeOfDayInfo?
    ): ZonedDateTime {
        val base = eventDate.minusDays(advanceDays.toLong())
        return when {
            explicitTime != null && explicitTime.explicit ->
                base.withHour(explicitTime.hour).withMinute(explicitTime.minute).withSecond(0).withNano(0)
            eventDate.hour >= 18 -> base.withHour(19).withMinute(0).withSecond(0).withNano(0)
            else -> base.withHour(9).withMinute(0).withSecond(0).withNano(0)
        }
    }

    private fun computeExpireArchiveDate(eventDate: ZonedDateTime, hasExplicitTime: Boolean): ZonedDateTime {
        val endOfDay = eventDate.withHour(23).withMinute(59).withSecond(59).withNano(0)
        if (!hasExplicitTime) return endOfDay
        val plus12h = eventDate.plusHours(12)
        return if (plus12h.isAfter(endOfDay)) plus12h else endOfDay
    }

    fun resolveFromText(
        text: String,
        referenceMs: Long = System.currentTimeMillis(),
        anchorEventIso: String? = null
    ): ResolvedTemporalEvent {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return ResolvedTemporalEvent()

        val zone = ZoneId.systemDefault()
        val refZdt = Instant.ofEpochMilli(referenceMs).atZone(zone)
        val baseDate = refZdt.toLocalDate()
        val refMondayIdx = (dayOfWeekToJsIndex(baseDate.dayOfWeek) + 6) % 7
        val timeInfo = extractTimeOfDay(trimmed)

        // 0. Advance reminder rule
        val advMatch = Regex("提前\\s*([0-9一二两三四五六七八九十]{1,3})\\s*天").find(trimmed)
        if (advMatch != null && !anchorEventIso.isNullOrEmpty()) {
            val anchorMs = parseIsoMs(anchorEventIso)
            if (anchorMs != null) {
                val advDays = maxOf(1, parseChineseNumber(advMatch.groupValues[1]))
                val anchorDate = Instant.ofEpochMilli(anchorMs).atZone(zone)
                val remindDate = computeAdvanceRemindAt(anchorDate, advDays, timeInfo)
                val expireDate = computeExpireArchiveDate(anchorDate, true)
                return ResolvedTemporalEvent(
                    eventAt = formatIso(anchorDate),
                    remindAt = formatIso(remindDate),
                    expireArchiveAt = formatIso(expireDate),
                    rawPhrase = advMatch.value,
                    hasExplicitTime = timeInfo?.explicit == true,
                    isRelativeResolved = true
                )
            }
        }

        // 1. Half hour / N hours later
        if (trimmed.contains("半小时后")) {
            val t = refZdt.plusMinutes(30).withSecond(0).withNano(0)
            return ResolvedTemporalEvent(
                eventAt = formatIso(t),
                remindAt = formatIso(t),
                expireArchiveAt = formatIso(computeExpireArchiveDate(t, true)),
                rawPhrase = "半小时后",
                hasExplicitTime = true,
                isRelativeResolved = true
            )
        }
        Regex("([0-9一二两三四五六七八九十]{1,3})\\s*个?小时后").find(trimmed)?.let { hm ->
            val h = parseChineseNumber(hm.groupValues[1])
            if (h in 1..240) {
                val t = refZdt.plusHours(h.toLong()).withSecond(0).withNano(0)
                return ResolvedTemporalEvent(
                    eventAt = formatIso(t),
                    remindAt = formatIso(t),
                    expireArchiveAt = formatIso(computeExpireArchiveDate(t, true)),
                    rawPhrase = hm.value,
                    hasExplicitTime = true,
                    isRelativeResolved = true
                )
            }
        }

        var targetDay: LocalDate? = null
        var rawPhrase: String? = null
        var isRelative = false
        var defaultHour = 9
        var defaultMinute = 0
        var treatAsDeadlineEndOfDay = false

        // 2. Explicit YYYY-MM-DD
        Regex("(\\d{4})\\s*[-/年]\\s*(\\d{1,2})\\s*[-/月]\\s*(\\d{1,2})\\s*日?").find(trimmed)?.let { fm ->
            val y = fm.groupValues[1].toIntOrNull() ?: 0
            val mo = fm.groupValues[2].toIntOrNull() ?: 0
            val d = fm.groupValues[3].toIntOrNull() ?: 0
            runCatching { LocalDate.of(y, mo, d) }.getOrNull()?.let {
                targetDay = it
                rawPhrase = fm.value
                isRelative = false
            }
        }

        // 3. N months later
        if (targetDay == null) {
            Regex("([0-9一二两三四五六七八九十]{1,3})\\s*个?月后").find(trimmed)?.let { mm ->
                val months = parseChineseNumber(mm.groupValues[1])
                if (months in 1..60) {
                    targetDay = baseDate.plusMonths(months.toLong())
                    rawPhrase = mm.value
                    isRelative = true
                    defaultHour = 9
                }
            }
        }

        // 4. 下周[一..日] / 下周末 / 下周
        if (targetDay == null) {
            val nwd = Regex("下个?周([一二三四五六日天])").find(trimmed)
            if (nwd != null) {
                val targetMonIdx = (weekdayCharToJsIndex(nwd.groupValues[1][0]) + 6) % 7
                targetDay = baseDate.plusDays(((7 - refMondayIdx) + targetMonIdx).toLong())
                rawPhrase = nwd.value
                isRelative = true
                defaultHour = 10
            } else if (trimmed.contains("下周末")) {
                targetDay = baseDate.plusDays(((7 - refMondayIdx) + 5).toLong())
                rawPhrase = "下周末"
                isRelative = true
                defaultHour = 10
            } else if (Regex("下个?周").containsMatchIn(trimmed)) {
                targetDay = baseDate.plusDays((7 - refMondayIdx).toLong())
                rawPhrase = "下周"
                isRelative = true
                defaultHour = 9
            }
        }

        // 5. 本周/这周
        if (targetDay == null) {
            val twd = Regex("(?:本周|这周)([一二三四五六日天])").find(trimmed)
            if (twd != null) {
                val targetMonIdx = (weekdayCharToJsIndex(twd.groupValues[1][0]) + 6) % 7
                var delta = targetMonIdx - refMondayIdx
                if (delta < 0) delta += 7
                targetDay = baseDate.plusDays(delta.toLong())
                rawPhrase = twd.value
                isRelative = true
                defaultHour = 10
            } else if (trimmed.contains("本周末") || trimmed.contains("这周末")) {
                val delta = maxOf(0, 5 - refMondayIdx)
                targetDay = baseDate.plusDays(delta.toLong())
                rawPhrase = if (trimmed.contains("本周末")) "本周末" else "这周末"
                isRelative = true
                defaultHour = 10
            }
        }

        // 6. 下个月X号
        if (targetDay == null) {
            Regex("下个?月\\s*(\\d{1,2})\\s*[号日]").find(trimmed)?.let { nm ->
                val d = nm.groupValues[1].toIntOrNull() ?: 0
                val nextMonth = baseDate.plusMonths(1)
                val safeDay = d.coerceIn(1, nextMonth.lengthOfMonth())
                if (d in 1..31) {
                    targetDay = nextMonth.withDayOfMonth(safeDay)
                    rawPhrase = nm.value
                    isRelative = true
                }
            }
        }

        // 7. 大后天 / 后天 / 明天 / 今天
        if (targetDay == null) {
            when {
                trimmed.contains("大后天") -> { targetDay = baseDate.plusDays(3); rawPhrase = "大后天"; isRelative = true }
                trimmed.contains("后天") -> { targetDay = baseDate.plusDays(2); rawPhrase = "后天"; isRelative = true }
                trimmed.contains("明天") || trimmed.contains("明早") || trimmed.contains("明晚") -> {
                    targetDay = baseDate.plusDays(1)
                    rawPhrase = when {
                        trimmed.contains("明晚") -> { defaultHour = 19; "明晚" }
                        trimmed.contains("明早") -> "明早"
                        else -> "明天"
                    }
                    isRelative = true
                }
                trimmed.contains("今天") || trimmed.contains("今早") || trimmed.contains("今晚") -> {
                    targetDay = baseDate
                    rawPhrase = when {
                        trimmed.contains("今晚") -> { defaultHour = 19; "今晚" }
                        trimmed.contains("今早") -> "今早"
                        else -> "今天"
                    }
                    isRelative = true
                }
            }
        }

        // 8. N天后 / N天内 / 剩N天
        if (targetDay == null) {
            val dm = Regex("(?:剩|还有)?\\s*([0-9一二两三四五六七八九十]{1,3})\\s*天(?:后|内|预约|过期|到期)?").find(trimmed)
            if (dm != null && listOf("天后", "天内", "剩", "还有").any { trimmed.contains(it) }) {
                val nDays = parseChineseNumber(dm.groupValues[1])
                if (nDays in 0..3650) {
                    targetDay = baseDate.plusDays(nDays.toLong())
                    rawPhrase = dm.value.trim()
                    isRelative = true
                    treatAsDeadlineEndOfDay = timeInfo?.explicit != true && (trimmed.contains("剩") || trimmed.contains("内"))
                    if (treatAsDeadlineEndOfDay) {
                        defaultHour = 23; defaultMinute = 59
                    }
                }
            }
        }

        // 9. Bare 周[一..日]
        if (targetDay == null) {
            Regex("(?:星期|周)([一二三四五六日天])").find(trimmed)?.let { bw ->
                val targetJs = weekdayCharToJsIndex(bw.groupValues[1][0])
                var delta = (targetJs - dayOfWeekToJsIndex(baseDate.dayOfWeek) + 7) % 7
                if (delta == 0 && timeInfo != null) {
                    val check = baseDate.atTime(timeInfo.hour, timeInfo.minute).atZone(zone)
                    if (check.isBefore(refZdt)) delta = 7
                }
                targetDay = baseDate.plusDays(delta.toLong())
                rawPhrase = bw.value
                isRelative = true
            }
        }

        // 10. M月D日 / MM-DD
        if (targetDay == null) {
            val md = Regex("(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]?").find(trimmed)
            val dash = if (md == null) Regex("\\b(\\d{1,2})-(\\d{1,2})\\b").find(trimmed) else null
            val chosen = md ?: dash
            if (chosen != null) {
                val mo = chosen.groupValues[1].toIntOrNull() ?: 0
                val d = chosen.groupValues[2].toIntOrNull() ?: 0
                runCatching { LocalDate.of(baseDate.year, mo, d) }.getOrNull()?.let { cand0 ->
                    val cand = if (cand0.isBefore(baseDate.minusDays(1))) {
                        runCatching { LocalDate.of(baseDate.year + 1, mo, d) }.getOrDefault(cand0)
                    } else cand0
                    targetDay = cand
                    rawPhrase = chosen.value
                    isRelative = false
                    if (trimmed.contains("前有效") || trimmed.contains("截止") || trimmed.contains("过期") || dash != null) {
                        treatAsDeadlineEndOfDay = true
                        defaultHour = 23; defaultMinute = 59
                    }
                }
            }
        }

        val day = targetDay ?: return ResolvedTemporalEvent()
        val hour = timeInfo?.hour ?: defaultHour
        val minute = timeInfo?.minute ?: defaultMinute
        val sec = if (treatAsDeadlineEndOfDay && timeInfo?.explicit != true) 59 else 0
        val eventZdt = ZonedDateTime.of(day, LocalTime.of(hour, minute, sec), zone)

        val hasExplicitTime = timeInfo?.explicit == true
        val remindZdt = when {
            advMatch != null -> computeAdvanceRemindAt(eventZdt, maxOf(1, parseChineseNumber(advMatch.groupValues[1])), null)
            eventZdt.hour >= 10 && hasExplicitTime -> eventZdt.minusHours(1)
            else -> eventZdt
        }
        val expireZdt = computeExpireArchiveDate(eventZdt, hasExplicitTime)
        return ResolvedTemporalEvent(
            eventAt = formatIso(eventZdt),
            remindAt = formatIso(remindZdt),
            expireArchiveAt = formatIso(expireZdt),
            rawPhrase = rawPhrase,
            hasExplicitTime = hasExplicitTime,
            isRelativeResolved = isRelative
        )
    }

    fun formatFullEventDate(iso: String): String {
        val ms = parseIsoMs(iso) ?: return iso
        val d = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        val datePart = "${d.year}年${d.monthValue}月${d.dayOfMonth}日"
        return if (d.hour == 23 && d.minute == 59) datePart else "$datePart ${pad2(d.hour)}:${pad2(d.minute)}"
    }

    fun formatShortEventDate(iso: String, nowMs: Long = System.currentTimeMillis()): String {
        val ms = parseIsoMs(iso) ?: return iso
        val d = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        val dayDiff = abs(ms - nowMs) / (24L * 60L * 60L * 1000L)
        val datePart = if (dayDiff > 90) "${d.year}年${d.monthValue}月${d.dayOfMonth}日" else "${d.monthValue}月${d.dayOfMonth}日"
        return if (d.hour == 23 && d.minute == 59) datePart else "$datePart ${pad2(d.hour)}:${pad2(d.minute)}"
    }

    fun formatCompactDateOnly(iso: String, nowMs: Long = System.currentTimeMillis()): String {
        val ms = parseIsoMs(iso) ?: return ""
        val d = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
        val dayDiff = abs(ms - nowMs) / (24L * 60L * 60L * 1000L)
        return if (dayDiff > 90) "${d.year}年${d.monthValue}月${d.dayOfMonth}日" else "${d.monthValue}月${d.dayOfMonth}日"
    }

    fun isExpired(card: MemoryCard, nowMs: Long = System.currentTimeMillis()): Boolean {
        val expIso = card.expireArchiveAt ?: card.aiFields?.expireArchiveAt ?: return false
        val expMs = parseIsoMs(expIso) ?: return false
        return expMs < nowMs
    }

    fun formatDynamicUrgencyBadge(card: MemoryCard, nowMs: Long = System.currentTimeMillis()): String? {
        val targetIso = card.eventAt ?: card.remindAt ?: card.aiFields?.eventAt ?: card.aiFields?.remindAt
            ?: return card.urgencyBadge
        val targetMs = parseIsoMs(targetIso) ?: return card.urgencyBadge
        val expireIso = card.expireArchiveAt ?: card.aiFields?.expireArchiveAt
        if (!expireIso.isNullOrEmpty()) {
            val expMs = parseIsoMs(expireIso)
            if (expMs != null && expMs < nowMs) return null
        }
        if (targetMs < nowMs) return "已到期"

        val zone = ZoneId.systemDefault()
        val d = Instant.ofEpochMilli(targetMs).atZone(zone)
        val today = Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate()
        val dayDiff = ChronoUnit.DAYS.between(today, d.toLocalDate()).toInt()
        val hhmm = "${pad2(d.hour)}:${pad2(d.minute)}"
        val isAllDay = d.hour == 23 && d.minute == 59

        return when {
            dayDiff == 0 -> {
                val hours = ceil((targetMs - nowMs) / 3600000.0).toInt()
                when {
                    !isAllDay && hours <= 6 -> if (hours <= 1) "1小时内" else "剩${hours}小时"
                    isAllDay -> "今天截止"
                    else -> "今天 $hhmm"
                }
            }
            dayDiff == 1 -> if (isAllDay) "明天截止" else "明天 $hhmm"
            dayDiff == 2 -> if (isAllDay) "后天截止" else "后天 $hhmm"
            dayDiff in 3..6 -> {
                if (isAllDay) "剩${dayDiff}天"
                else "${d.monthValue}/${d.dayOfMonth} ${WEEKDAY_LABELS[dayOfWeekToJsIndex(d.dayOfWeek)]} $hhmm"
            }
            dayDiff > 90 -> "${d.year}-${pad2(d.monthValue)}-${pad2(d.dayOfMonth)}"
            else -> if (isAllDay) "${d.monthValue}月${d.dayOfMonth}日截止" else "${d.monthValue}月${d.dayOfMonth}日 $hhmm"
        }
    }

    fun replaceRelativePhraseWithConcreteDate(
        text: String,
        resolved: ResolvedTemporalEvent,
        nowMs: Long = System.currentTimeMillis()
    ): String {
        if (!resolved.isRelativeResolved || resolved.eventAt == null || resolved.rawPhrase == null) return text
        val concrete = formatCompactDateOnly(resolved.eventAt, nowMs)
        if (concrete.isEmpty()) return text
        if (text.contains(resolved.rawPhrase)) return text.replace(resolved.rawPhrase, concrete)
        val fallbackWords = listOf(
            "下周一", "下周二", "下周三", "下周四", "下周五", "下周六", "下周日", "下周天",
            "下周末", "大后天", "后天", "明天", "明晚", "明早", "下周"
        )
        for (w in fallbackWords) {
            if (text.contains(w)) return text.replace(w, concrete)
        }
        return text
    }

    fun parseLocalDateTimeMs(date: LocalDate, hour: Int = 9, minute: Int = 0): Long =
        LocalDateTime.of(date, LocalTime.of(hour, minute)).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
}
