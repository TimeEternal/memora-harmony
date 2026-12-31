package com.timeeternal.memora.services.engine

import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters

data class FoldedTextResult(val folded: String, val offsets: IntArray) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is FoldedTextResult) return false
        return folded == other.folded && offsets.contentEquals(other.offsets)
    }

    override fun hashCode(): Int = 31 * folded.hashCode() + offsets.contentHashCode()
}

data class TextMatchSpan(val start: Int, val end: Int)
data class TextHighlightSegment(val text: String, val highlighted: Boolean)
data class ExcerptResult(val excerpt: String, val segments: List<TextHighlightSegment>)

data class ParsedSearchQuery(
    val raw: String,
    var freeText: String = "",
    var category: String = "",
    var spaceHint: String = "",
    var privacyFilter: String = "",
    var includeArchived: Boolean = false,
    var timeLabel: String = "",
    var afterMs: Long = 0L,
    var beforeMs: Long = 0L,
    val activeFilters: MutableList<String> = mutableListOf(),
    var conflict: Boolean = false
)

data class PinyinMatchResult(val matched: Boolean, val rank: Int, val spans: List<TextMatchSpan>)

private data class PinyinUnit(
    val start: Int,
    val end: Int,
    val syllables: List<String>,
    val isHan: Boolean
)

private data class TimeWindowSpec(val afterMs: Long, val beforeMs: Long, val label: String)

private const val DAY_MS: Long = 24L * 60L * 60L * 1000L

private val PINYIN_SINGLE_ENTRIES: Map<Char, String> = mapOf(
    '西' to "xi", '湖' to "hu", '杭' to "hang", '州' to "zhou", '上' to "shang", '海' to "hai", '北' to "bei", '京' to "jing",
    '深' to "shen", '圳' to "zhen", '广' to "guang", '成' to "cheng", '渝' to "yu", '宁' to "ning", '苏' to "su", '南' to "nan",
    '东' to "dong", '城' to "cheng", '拱' to "gong", '墅' to "shu", '滨' to "bin", '江' to "jiang", '银' to "yin", '泰' to "tai",
    '庆' to "qing", '津' to "jin", '汉' to "han", '蓉' to "rong", '厦' to "xia", '岛' to "dao", '福' to "fu", '青' to "qing",
    '沈' to "shen", '阳' to "yang", '安' to "an", '郑' to "zheng", '昆' to "kun", '贵' to "gui", '兰' to "lan", '哈' to "ha",
    '万' to "wan", '象' to "xiang", '路' to "lu", '街' to "jie", '大' to "da", '道' to "dao", '号' to "hao", '楼' to "lou",
    '层' to "ceng", '门' to "men", '口' to "kou", '站' to "zhan", '场' to "chang", '馆' to "guan", '院' to "yuan", '园' to "yuan",
    '桥' to "qiao", '塔' to "ta", '寺' to "si", '山' to "shan", '河' to "he", '边' to "bian", '附' to "fu", '近' to "jin",
    '雷' to "lei", '峰' to "feng", '灵' to "ling", '隐' to "yin", '云' to "yun", '丽' to "li", '理' to "li", '桂' to "gui",
    '烧' to "shao", '烤' to "kao", '肉' to "rou", '炭' to "tan", '火' to "huo", '锅' to "guo", '底' to "di", '捞' to "lao",
    '餐' to "can", '厅' to "ting", '饭' to "fan", '吃' to "chi", '喝' to "he", '茶' to "cha", '咖' to "ka", '啡' to "fei",
    '店' to "dian", '菜' to "cai", '谱' to "pu", '食' to "shi", '双' to "shuang", '人' to "ren", '套' to "tao", '包' to "bao",
    '间' to "jian", '窗' to "chuang", '靠' to "kao", '味' to "wei", '甜' to "tian", '面' to "mian", '粉' to "fen", '鱼' to "yu",
    '牛' to "niu", '羊' to "yang", '鸡' to "ji", '虾' to "xia", '蟹' to "xie", '聚' to "ju", '约' to "yue", '宴' to "yan",
    '券' to "quan", '团' to "tuan", '购' to "gou", '折' to "zhe", '付' to "fu", '实' to "shi", '原' to "yuan", '价' to "jia",
    '元' to "yuan", '订' to "ding", '单' to "dan", '保' to "bao", '修' to "xiu", '质' to "zhi", '发' to "fa", '票' to "piao",
    '码' to "ma", '取' to "qu", '件' to "jian", '快' to "kuai", '递' to "di", '驿' to "yi", '丰' to "feng", '巢' to "chao",
    '裹' to "guo", '预' to "yu", '期' to "qi", '限' to "xian", '有' to "you", '效' to "xiao", '截' to "jie", '止' to "zhi",
    '演' to "yan", '唱' to "chang", '会' to "hui", '影' to "ying", '机' to "ji", '车' to "che", '登' to "deng",
    '停' to "ting", '位' to "wei", '库' to "ku", '地' to "di", '下' to "xia", '负' to "fu", '泊' to "bo", '导' to "dao",
    '航' to "hang", '旅' to "lv", '游' to "you", '攻' to "gong", '略' to "lve", '民' to "min", '宿' to "su", '酒' to "jiu",
    '景' to "jing", '点' to "dian", '线' to "xian", '飞' to "fei", '铁' to "tie", '高' to "gao", '班' to "ban",
    '新' to "xin", '家' to "jia", '装' to "zhuang", '书' to "shu", '房' to "fang", '桌' to "zhuo", '椅' to "yi", '木' to "mu",
    '胡' to "hu", '桃' to "tao", '具' to "ju", '灯' to "deng", '瓷' to "ci", '砖' to "zhuan", '空' to "kong", '尺' to "chi",
    '物' to "wu", '业' to "ye", '材' to "cai", '料' to "liao", '提' to "ti", '交' to "jiao", '改' to "gai", '通' to "tong",
    '知' to "zhi", '醒' to "xing", '备' to "bei", '案' to "an", '办' to "ban", '宽' to "kuan", '带' to "dai",
    '身' to "shen", '份' to "fen", '证' to "zheng", '卡' to "ka", '密' to "mi", '私' to "si", '复' to "fu",
    '医' to "yi", '诊' to "zhen", '药' to "yao", '检' to "jian", '病' to "bing", '历' to "li", '显' to "xian", '示' to "shi",
    '器' to "qi", '电' to "dian", '脑' to "nao", '手' to "shou", '屏' to "ping", '爸' to "ba", '妈' to "ma", '朋' to "peng",
    '友' to "you", '娃' to "wa", '孩' to "hai", '伴' to "ban", '侣' to "lv", '周' to "zhou", '末' to "mo", '今' to "jin",
    '明' to "ming", '昨' to "zuo", '天' to "tian", '年' to "nian", '月' to "yue", '日' to "ri", '晚' to "wan", '早' to "zao",
    '午' to "wu", '拾' to "shi", '忆' to "yi", '我' to "wo", '的' to "de", '记' to "ji", '存' to "cun", '忘' to "wang",
    '清' to "qing", '风' to "feng", '苑' to "yuan", '小' to "xiao", '六' to "liu", '第' to "di", '畔' to "pan",
    '黑' to "hei", '色' to "se", '哑' to "ya", '光' to "guang", '腿' to "tui", '浅' to "qian", '纹' to "wen", '老' to "lao",
    '板' to "ban", '买' to "mai", '想' to "xiang", '去' to "qu", '找' to "zhao", '看' to "kan", '来' to "lai", '拿' to "na",
    '用' to "yong", '完' to "wan", '结' to "jie", '算' to "suan", '账' to "zhang", '租' to "zu", '水' to "shui", '费' to "fei",
    '核' to "he", '销' to "xiao", '退' to "tui", '款' to "kuan", '售' to "shou", '后' to "hou", '换' to "huan", '货' to "huo",
    '请' to "qing", '假' to "jia", '群' to "qun", '聊' to "liao", '话' to "hua", '联' to "lian", '系' to "xi", '址' to "zhi",
    '中' to "zhong", '华' to "hua", '商' to "shang", '圈' to "quan", '室' to "shi",
    '白' to "bai", '红' to "hong", '绿' to "lv", '蓝' to "lan", '金' to "jin", '暖' to "nuan", '冷' to "leng", '烫' to "tang",
    '一' to "yi", '二' to "er", '三' to "san", '四' to "si", '五' to "wu", '七' to "qi", '八' to "ba", '九' to "jiu",
    '十' to "shi", '百' to "bai", '千' to "qian", '个' to "ge", '是' to "shi", '不' to "bu", '在' to "zai", '到' to "dao",
    '从' to "cong", '和' to "he", '与' to "yu", '里' to "li", '外' to "wai", '内' to "nei", '左' to "zuo", '右' to "you",
    '前' to "qian", '时' to "shi", '分' to "fen", '秒' to "miao", '次' to "ci", '张' to "zhang", '条' to "tiao", '本' to "ben"
)

private val PINYIN_POLYPHONE_ENTRIES: Map<Char, List<String>> = mapOf(
    '重' to listOf("zhong", "chong"),
    '长' to listOf("chang", "zhang"),
    '行' to listOf("hang", "xing"),
    '乐' to listOf("le", "yue"),
    '调' to listOf("diao", "tiao"),
    '便' to listOf("bian", "pian"),
    '朝' to listOf("chao", "zhao"),
    '藏' to listOf("cang", "zang"),
    '单' to listOf("dan", "shan"),
    '区' to listOf("qu", "ou"),
    '会' to listOf("hui", "kuai"),
    '解' to listOf("jie", "xie"),
    '参' to listOf("can", "shen"),
    '度' to listOf("du", "duo"),
    '宿' to listOf("su", "xiu"),
    '校' to listOf("xiao", "jiao"),
    '率' to listOf("lv", "lu", "shuai"),
    '还' to listOf("hai", "huan"),
    '得' to listOf("de", "dei"),
    '数' to listOf("shu", "shuo"),
    '差' to listOf("cha", "chai"),
    '传' to listOf("chuan", "zhuan"),
    '省' to listOf("sheng", "xing")
)

private val NL_TIME_PHRASES = listOf(
    "上个月", "这个月", "近30天", "近7天", "昨天", "今天", "本周", "这周", "上周", "本月", "上月", "去年"
)

private val CATEGORY_ALIASES = mapOf(
    "coupon" to MemoryCategoryConst.COUPON, "券" to MemoryCategoryConst.COUPON, "团购" to MemoryCategoryConst.COUPON, "优惠券" to MemoryCategoryConst.COUPON,
    "dining" to MemoryCategoryConst.DINING, "food" to MemoryCategoryConst.DINING, "探店" to MemoryCategoryConst.DINING, "餐厅" to MemoryCategoryConst.DINING, "吃" to MemoryCategoryConst.DINING, "美食" to MemoryCategoryConst.DINING,
    "parking" to MemoryCategoryConst.PARKING, "车位" to MemoryCategoryConst.PARKING, "停车" to MemoryCategoryConst.PARKING,
    "pickup" to MemoryCategoryConst.PICKUP, "快递" to MemoryCategoryConst.PICKUP, "取件" to MemoryCategoryConst.PICKUP,
    "notice" to MemoryCategoryConst.NOTICE, "通知" to MemoryCategoryConst.NOTICE, "提醒" to MemoryCategoryConst.NOTICE,
    "order" to MemoryCategoryConst.ORDER, "订单" to MemoryCategoryConst.ORDER, "购物" to MemoryCategoryConst.ORDER,
    "reference" to MemoryCategoryConst.REFERENCE, "装修" to MemoryCategoryConst.REFERENCE, "参考" to MemoryCategoryConst.REFERENCE,
    "travel" to MemoryCategoryConst.TRAVEL, "攻略" to MemoryCategoryConst.TRAVEL, "旅游" to MemoryCategoryConst.TRAVEL,
    "medical" to MemoryCategoryConst.MEDICAL, "复查" to MemoryCategoryConst.MEDICAL, "医院" to MemoryCategoryConst.MEDICAL,
    "ticket" to MemoryCategoryConst.TICKET, "门票" to MemoryCategoryConst.TICKET, "演出" to MemoryCategoryConst.TICKET,
    "recipe" to MemoryCategoryConst.RECIPE, "菜谱" to MemoryCategoryConst.RECIPE, "食谱" to MemoryCategoryConst.RECIPE
)

/**
 * Clean-room text search utilities — 1:1 parity with HarmonyOS TextSearchToolkit.ets.
 */
object TextSearchToolkit {
    private fun isHanCode(code: Int): Boolean = code in 0x4e00..0x9fff

    private fun isWhitespace(ch: Char): Boolean =
        ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '\u00a0' || ch == '\u3000'

    private fun isAsciiAlphaNum(code: Int): Boolean =
        code in 48..57 || code in 65..90 || code in 97..122

    fun foldTextWithOffsets(text: String): FoldedTextResult {
        val sb = StringBuilder(text.length)
        val offsets = ArrayList<Int>(text.length + 1)
        var pendingSpacePos = -1
        var prevCharCode = 0

        for (i in text.indices) {
            val ch = text[i]
            val code = ch.code
            if (isWhitespace(ch)) {
                if (prevCharCode != 0 && pendingSpacePos < 0) {
                    pendingSpacePos = i
                }
                continue
            }
            if (pendingSpacePos >= 0) {
                val dropGap = isHanCode(prevCharCode) && isHanCode(code)
                if (!dropGap) {
                    sb.append(' ')
                    offsets.add(pendingSpacePos)
                }
                pendingSpacePos = -1
            }
            val lower = ch.lowercase()
            for (k in lower.indices) {
                sb.append(lower[k])
                offsets.add(i)
            }
            prevCharCode = code
        }
        offsets.add(text.length)
        return FoldedTextResult(sb.toString(), offsets.toIntArray())
    }

    private fun mergeSpans(spans: List<TextMatchSpan>): List<TextMatchSpan> {
        if (spans.size <= 1) return spans
        val sorted = spans.sortedWith(compareBy({ it.start }, { it.end }))
        val merged = mutableListOf(sorted.first())
        for (i in 1 until sorted.size) {
            val cur = sorted[i]
            val last = merged.last()
            if (cur.start <= last.end) {
                if (cur.end > last.end) merged[merged.lastIndex] = last.copy(end = cur.end)
            } else {
                merged.add(cur)
            }
        }
        return merged
    }

    private fun getCharSyllables(ch: Char): List<String> {
        PINYIN_POLYPHONE_ENTRIES[ch]?.let { return it }
        val single = PINYIN_SINGLE_ENTRIES[ch] ?: return emptyList()
        return if (single.contains('v')) listOf(single, single.replace('v', 'u')) else listOf(single)
    }

    private fun normalizeAsciiQuery(query: String): String {
        val sb = StringBuilder()
        for (ch in query) {
            if (isWhitespace(ch)) continue
            if (!isAsciiAlphaNum(ch.code)) return ""
            sb.append(ch.lowercaseChar())
        }
        return sb.toString()
    }

    private fun tokenizePinyin(text: String): List<PinyinUnit> {
        val units = mutableListOf<PinyinUnit>()
        for (i in text.indices) {
            val ch = text[i]
            val code = ch.code
            if (isHanCode(code)) {
                units.add(PinyinUnit(i, i + 1, getCharSyllables(ch), true))
            } else if (isAsciiAlphaNum(code)) {
                units.add(PinyinUnit(i, i + 1, listOf(ch.lowercase()), false))
            }
        }
        return units
    }

    private fun matchPinyinDfs(
        units: List<PinyinUnit>,
        aq: String,
        ui: Int,
        qi: Int,
        failed: MutableSet<String>
    ): Int {
        if (qi == aq.length) return ui
        if (ui >= units.size) return -1
        val key = "$ui:$qi"
        if (key in failed) return -1
        val unit = units[ui]
        val rem = aq.substring(qi)
        for (syl in unit.syllables) {
            if (syl.isEmpty()) continue
            if (syl.length > 1 && rem.startsWith(syl)) {
                val endFull = matchPinyinDfs(units, aq, ui + 1, qi + syl.length, failed)
                if (endFull > 0) return endFull
            }
            if (rem[0] == syl[0]) {
                val endInit = matchPinyinDfs(units, aq, ui + 1, qi + 1, failed)
                if (endInit > 0) return endInit
            }
            if (unit.isHan && rem.length < syl.length && syl.startsWith(rem)) {
                return ui + 1
            }
        }
        failed.add(key)
        return -1
    }

    fun matchPinyinQuery(text: String, query: String): PinyinMatchResult {
        val empty = PinyinMatchResult(false, 99, emptyList())
        val aq = normalizeAsciiQuery(query)
        if (aq.isEmpty() || text.isEmpty()) return empty
        val units = tokenizePinyin(text)
        if (units.isEmpty() || units.size > 160 || units.none { it.isHan && it.syllables.isNotEmpty() }) {
            return empty
        }
        val maxStart = if (aq.length == 1) 1 else units.size
        for (startIdx in 0 until maxStart) {
            if (units[startIdx].syllables.isEmpty()) continue
            val failed = mutableSetOf<String>()
            val endIdx = matchPinyinDfs(units, aq, startIdx, 0, failed)
            if (endIdx > startIdx) {
                val span = TextMatchSpan(units[startIdx].start, units[endIdx - 1].end)
                val rank = when {
                    startIdx == 0 && endIdx == units.size -> 0
                    startIdx == 0 -> 1
                    else -> 2
                }
                return PinyinMatchResult(true, rank, listOf(span))
            }
        }
        return empty
    }

    private fun resolveTimeToken(tokenLower: String, nowMs: Long): TimeWindowSpec? {
        val zone = ZoneId.systemDefault()
        val today = Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate()
        fun startMs(date: LocalDate): Long = date.atStartOfDay(zone).toInstant().toEpochMilli()

        return when (tokenLower) {
            "today", "今天" -> TimeWindowSpec(startMs(today), startMs(today.plusDays(1)), "今天")
            "yesterday", "昨天" -> TimeWindowSpec(startMs(today.minusDays(1)), startMs(today), "昨天")
            "week", "本周", "这周" -> {
                val mon = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
                TimeWindowSpec(startMs(mon), startMs(mon.plusDays(7)), "本周")
            }
            "上周" -> {
                val thisMon = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
                TimeWindowSpec(startMs(thisMon.minusDays(7)), startMs(thisMon), "上周")
            }
            "month", "本月", "这个月" -> {
                val first = today.withDayOfMonth(1)
                TimeWindowSpec(startMs(first), startMs(first.plusMonths(1)), "本月")
            }
            "上个月", "上月" -> {
                val first = today.withDayOfMonth(1)
                TimeWindowSpec(startMs(first.minusMonths(1)), startMs(first), "上个月")
            }
            "去年" -> {
                val thisYear = LocalDate.of(today.year, 1, 1)
                TimeWindowSpec(startMs(thisYear.minusYears(1)), startMs(thisYear), "去年")
            }
            "7d", "近7天" -> TimeWindowSpec(nowMs - 7 * DAY_MS, nowMs + DAY_MS, "近7天")
            "30d", "近30天" -> TimeWindowSpec(nowMs - 30 * DAY_MS, nowMs + DAY_MS, "近30天")
            else -> null
        }
    }

    fun parseSearchQuery(raw: String, nowMs: Long = System.currentTimeMillis()): ParsedSearchQuery {
        val parsed = ParsedSearchQuery(raw = raw)
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return parsed

        fun applyTime(tw: TimeWindowSpec) {
            val nextAfter = if (parsed.afterMs == 0L) tw.afterMs else maxOf(parsed.afterMs, tw.afterMs)
            val nextBefore = if (parsed.beforeMs == 0L) tw.beforeMs else minOf(parsed.beforeMs, tw.beforeMs)
            parsed.afterMs = nextAfter
            parsed.beforeMs = nextBefore
            parsed.timeLabel = tw.label
            parsed.activeFilters.add("时间:${tw.label}")
            if (nextAfter >= nextBefore) parsed.conflict = true
        }

        val tokens = trimmed.split(Regex("\\s+"))
        val kept = mutableListOf<String>()

        for (tok in tokens) {
            val lower = tok.lowercase()
            val asciiColon = tok.indexOf(':')
            val fullColon = tok.indexOf('：')
            val colonIdx = when {
                asciiColon > 0 && fullColon > 0 -> minOf(asciiColon, fullColon)
                asciiColon > 0 -> asciiColon
                fullColon > 0 -> fullColon
                else -> -1
            }

            if (colonIdx > 0) {
                val prefix = tok.substring(0, colonIdx).lowercase()
                val rawPrefix = tok.substring(0, colonIdx)
                val rest = tok.substring(colonIdx + 1).trim()

                if (prefix == "archived" || prefix == "归档" || prefix == "已用完") {
                    parsed.includeArchived = true
                    parsed.activeFilters.add("包含归档")
                    if (rest.isNotEmpty()) kept.add(rest)
                    continue
                }
                if (prefix == "private" || prefix == "私密" || prefix == "仅本机") {
                    if (parsed.privacyFilter.isNotEmpty() && parsed.privacyFilter != "local_only") {
                        parsed.conflict = true
                    } else {
                        parsed.privacyFilter = "local_only"
                        parsed.activeFilters.add("仅本机")
                    }
                    if (rest.isNotEmpty()) kept.add(rest)
                    continue
                }
                if ((prefix == "in" || prefix == "空间" || prefix == "在") && rest.isNotEmpty()) {
                    if (parsed.spaceHint.isNotEmpty() && !parsed.spaceHint.equals(rest, ignoreCase = true)) {
                        parsed.conflict = true
                    } else {
                        parsed.spaceHint = rest
                        parsed.activeFilters.add("空间:$rest")
                    }
                    continue
                }
                if (prefix == "date" || prefix == "time" || prefix == "时间") {
                    val twPref = resolveTimeToken(rest.lowercase(), nowMs)
                    if (twPref != null) {
                        applyTime(twPref)
                        continue
                    }
                }
                val mappedCat = CATEGORY_ALIASES[prefix]
                if (mappedCat != null) {
                    if (parsed.category.isNotEmpty() && parsed.category != mappedCat) {
                        parsed.conflict = true
                    } else {
                        parsed.category = mappedCat
                        parsed.activeFilters.add("类型:$rawPrefix")
                    }
                    if (rest.isNotEmpty()) kept.add(rest)
                    continue
                }
            }

            val exactTw = resolveTimeToken(lower, nowMs)
            if (exactTw != null) {
                applyTime(exactTw)
                continue
            }

            var remaining = tok
            for (phrase in NL_TIME_PHRASES) {
                if (remaining.contains(phrase)) {
                    val twNl = resolveTimeToken(phrase, nowMs)
                    if (twNl != null) {
                        applyTime(twNl)
                        remaining = remaining.replace(phrase, " ").trim()
                    }
                }
            }
            if (remaining.isNotEmpty()) kept.add(remaining)
        }

        parsed.freeText = kept.joinToString(" ").trim()
        return parsed
    }

    private fun inferCardTimestampMs(card: MemoryCard, nowMs: Long): Long {
        val cap = card.capturedAt
        if (!cap.isNullOrEmpty()) {
            val normalized = cap.replace(' ', 'T')
            runCatching { OffsetDateTime.parse(normalized).toInstant().toEpochMilli() }.getOrNull()?.let { return it }
            runCatching { Instant.parse(normalized).toEpochMilli() }.getOrNull()?.let { return it }
            runCatching {
                java.time.LocalDateTime.parse(normalized).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            }.getOrNull()?.let { return it }
        }
        val label = card.updatedAtLabel
        return when {
            label.contains("刚刚") || label.contains("小时前") || label.contains("分钟前") || label.contains("今天") -> nowMs
            label.contains("昨天") -> nowMs - DAY_MS
            listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日").any { label.contains(it) } -> nowMs - 3 * DAY_MS
            else -> card.createdAtMs ?: 0L
        }
    }

    fun matchesTimeWindow(
        card: MemoryCard,
        afterMs: Long,
        beforeMs: Long,
        nowMs: Long = System.currentTimeMillis()
    ): Boolean {
        if (afterMs == 0L && beforeMs == 0L) return true
        val ts = inferCardTimestampMs(card, nowMs)
        if (ts == 0L) return false
        if (afterMs != 0L && ts < afterMs) return false
        if (beforeMs != 0L && ts >= beforeMs) return false
        return true
    }

    fun findMatchSpans(text: String, query: String): List<TextMatchSpan> {
        if (text.isEmpty() || query.trim().isEmpty()) return emptyList()
        val parsed = parseSearchQuery(query)
        val targetQuery = parsed.freeText.ifEmpty { query.trim() }
        val qFold = foldTextWithOffsets(targetQuery).folded
        if (qFold.isEmpty()) return emptyList()

        val srcRes = foldTextWithOffsets(text)
        val rawSpans = mutableListOf<TextMatchSpan>()
        var from = 0
        while (from < srcRes.folded.length) {
            val idx = srcRes.folded.indexOf(qFold, from)
            if (idx < 0) break
            val start = srcRes.offsets[idx]
            val end = srcRes.offsets[idx + qFold.length]
            if (end > start) rawSpans.add(TextMatchSpan(start, end))
            from = idx + maxOf(1, qFold.length)
        }
        if (rawSpans.isNotEmpty()) return mergeSpans(rawSpans)

        val py = matchPinyinQuery(text, targetQuery)
        return if (py.matched) py.spans else emptyList()
    }

    fun splitHighlightSegments(text: String, query: String): List<TextHighlightSegment> {
        if (text.isEmpty()) return emptyList()
        val spans = findMatchSpans(text, query)
        if (spans.isEmpty()) return listOf(TextHighlightSegment(text, false))
        val segments = mutableListOf<TextHighlightSegment>()
        var cursor = 0
        for (s in spans) {
            if (s.start > cursor) segments.add(TextHighlightSegment(text.substring(cursor, s.start), false))
            segments.add(TextHighlightSegment(text.substring(s.start, s.end), true))
            cursor = s.end
        }
        if (cursor < text.length) segments.add(TextHighlightSegment(text.substring(cursor), false))
        return segments
    }

    fun buildHighlightedExcerpt(text: String, query: String, maxLength: Int = 64): ExcerptResult {
        val cleaned = text.trim()
        if (cleaned.isEmpty()) return ExcerptResult("", emptyList())
        if (cleaned.length <= maxLength) {
            return ExcerptResult(cleaned, splitHighlightSegments(cleaned, query))
        }
        val spans = findMatchSpans(cleaned, query)
        if (spans.isNotEmpty()) {
            val first = spans.first()
            val matchWidth = first.end - first.start
            val effectiveMax = maxOf(maxLength, matchWidth + 8)
            val winStart = (first.start - (effectiveMax - matchWidth) / 3)
                .coerceIn(0, maxOf(0, cleaned.length - effectiveMax))
            val winEnd = minOf(cleaned.length, winStart + effectiveMax)
            val prefix = if (winStart > 0) "…" else ""
            val suffix = if (winEnd < cleaned.length) "…" else ""
            val snippet = "$prefix${cleaned.substring(winStart, winEnd)}$suffix"
            return ExcerptResult(snippet, splitHighlightSegments(snippet, query))
        }
        val head = "${cleaned.take(maxLength)}…"
        return ExcerptResult(head, listOf(TextHighlightSegment(head, false)))
    }
}
