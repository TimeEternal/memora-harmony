import { MemoryCard, MemoryCategory, MemoryPrivacy } from '../../model/MemoraModels';

export interface FoldedTextResult {
  folded: string;
  offsets: number[];
}

export interface TextMatchSpan {
  start: number;
  end: number;
}

export interface TextHighlightSegment {
  text: string;
  highlighted: boolean;
}

export interface ExcerptResult {
  excerpt: string;
  segments: TextHighlightSegment[];
}

export interface ParsedSearchQuery {
  raw: string;
  freeText: string;
  category: MemoryCategory | '';
  spaceHint: string;
  privacyFilter: MemoryPrivacy | '';
  includeArchived: boolean;
  timeLabel: string;
  afterMs: number;
  beforeMs: number;
  activeFilters: string[];
  conflict: boolean;
}

export interface PinyinMatchResult {
  matched: boolean;
  rank: number;
  spans: TextMatchSpan[];
}

interface PinyinUnit {
  start: number;
  end: number;
  syllables: string[];
  isHan: boolean;
}

interface TimeWindowSpec {
  afterMs: number;
  beforeMs: number;
  label: string;
}

const DAY_MS: number = 24 * 60 * 60 * 1000;

/**
 * Clean-room compact Han-to-Pinyin table covering common everyday memory terms
 * (cities, landmarks, dining, vouchers, orders, pickup, parking, home, travel).
 */
const PINYIN_SINGLE_ENTRIES: Record<string, string> = {
  '西': 'xi', '湖': 'hu', '杭': 'hang', '州': 'zhou', '上': 'shang', '海': 'hai', '北': 'bei', '京': 'jing',
  '深': 'shen', '圳': 'zhen', '广': 'guang', '成': 'cheng', '渝': 'yu', '宁': 'ning', '苏': 'su', '南': 'nan',
  '东': 'dong', '城': 'cheng', '拱': 'gong', '墅': 'shu', '滨': 'bin', '江': 'jiang', '银': 'yin', '泰': 'tai',
  '庆': 'qing', '津': 'jin', '汉': 'han', '蓉': 'rong', '厦': 'xia', '岛': 'dao', '福': 'fu', '青': 'qing',
  '沈': 'shen', '阳': 'yang', '安': 'an', '郑': 'zheng', '昆': 'kun', '贵': 'gui', '兰': 'lan', '哈': 'ha',
  '万': 'wan', '象': 'xiang', '路': 'lu', '街': 'jie', '大': 'da', '道': 'dao', '号': 'hao', '楼': 'lou',
  '层': 'ceng', '门': 'men', '口': 'kou', '站': 'zhan', '场': 'chang', '馆': 'guan', '院': 'yuan', '园': 'yuan',
  '桥': 'qiao', '塔': 'ta', '寺': 'si', '山': 'shan', '河': 'he', '边': 'bian', '附': 'fu', '近': 'jin',
  '雷': 'lei', '峰': 'feng', '灵': 'ling', '隐': 'yin', '云': 'yun', '丽': 'li', '理': 'li', '桂': 'gui',
  '烧': 'shao', '烤': 'kao', '肉': 'rou', '炭': 'tan', '火': 'huo', '锅': 'guo', '底': 'di', '捞': 'lao',
  '餐': 'can', '厅': 'ting', '饭': 'fan', '吃': 'chi', '喝': 'he', '茶': 'cha', '咖': 'ka', '啡': 'fei',
  '店': 'dian', '菜': 'cai', '谱': 'pu', '食': 'shi', '双': 'shuang', '人': 'ren', '套': 'tao', '包': 'bao',
  '间': 'jian', '窗': 'chuang', '靠': 'kao', '味': 'wei', '甜': 'tian', '面': 'mian', '粉': 'fen', '鱼': 'yu',
  '牛': 'niu', '羊': 'yang', '鸡': 'ji', '虾': 'xia', '蟹': 'xie', '聚': 'ju', '约': 'yue', '宴': 'yan',
  '券': 'quan', '团': 'tuan', '购': 'gou', '折': 'zhe', '付': 'fu', '实': 'shi', '原': 'yuan', '价': 'jia',
  '元': 'yuan', '订': 'ding', '单': 'dan', '保': 'bao', '修': 'xiu', '质': 'zhi', '发': 'fa', '票': 'piao',
  '码': 'ma', '取': 'qu', '件': 'jian', '快': 'kuai', '递': 'di', '驿': 'yi', '丰': 'feng', '巢': 'chao',
  '裹': 'guo', '预': 'yu', '期': 'qi', '限': 'xian', '有': 'you', '效': 'xiao', '截': 'jie', '止': 'zhi',
  '演': 'yan', '唱': 'chang', '会': 'hui', '影': 'ying', '机': 'ji', '车': 'che', '登': 'deng',
  '停': 'ting', '位': 'wei', '库': 'ku', '地': 'di', '下': 'xia', '负': 'fu', '泊': 'bo', '导': 'dao',
  '航': 'hang', '旅': 'lv', '游': 'you', '攻': 'gong', '略': 'lve', '民': 'min', '宿': 'su', '酒': 'jiu',
  '景': 'jing', '点': 'dian', '线': 'xian', '飞': 'fei', '铁': 'tie', '高': 'gao', '班': 'ban',
  '新': 'xin', '家': 'jia', '装': 'zhuang', '书': 'shu', '房': 'fang', '桌': 'zhuo', '椅': 'yi', '木': 'mu',
  '胡': 'hu', '桃': 'tao', '具': 'ju', '灯': 'deng', '瓷': 'ci', '砖': 'zhuan', '空': 'kong', '尺': 'chi',
  '物': 'wu', '业': 'ye', '材': 'cai', '料': 'liao', '提': 'ti', '交': 'jiao', '改': 'gai', '通': 'tong',
  '知': 'zhi', '醒': 'xing', '备': 'bei', '案': 'an', '办': 'ban', '宽': 'kuan', '带': 'dai',
  '身': 'shen', '份': 'fen', '证': 'zheng', '卡': 'ka', '密': 'mi', '私': 'si', '复': 'fu',
  '医': 'yi', '诊': 'zhen', '药': 'yao', '检': 'jian', '病': 'bing', '历': 'li', '显': 'xian', '示': 'shi',
  '器': 'qi', '电': 'dian', '脑': 'nao', '手': 'shou', '屏': 'ping', '爸': 'ba', '妈': 'ma', '朋': 'peng',
  '友': 'you', '娃': 'wa', '孩': 'hai', '伴': 'ban', '侣': 'lv', '周': 'zhou', '末': 'mo', '今': 'jin',
  '明': 'ming', '昨': 'zuo', '天': 'tian', '年': 'nian', '月': 'yue', '日': 'ri', '晚': 'wan', '早': 'zao',
  '午': 'wu', '拾': 'shi', '忆': 'yi', '我': 'wo', '的': 'de', '记': 'ji', '存': 'cun', '忘': 'wang',
  '清': 'qing', '风': 'feng', '苑': 'yuan', '小': 'xiao', '六': 'liu', '第': 'di', '畔': 'pan',
  '黑': 'hei', '色': 'se', '哑': 'ya', '光': 'guang', '腿': 'tui', '浅': 'qian', '纹': 'wen', '老': 'lao',
  '板': 'ban', '买': 'mai', '想': 'xiang', '去': 'qu', '找': 'zhao', '看': 'kan', '来': 'lai', '拿': 'na',
  '用': 'yong', '完': 'wan', '结': 'jie', '算': 'suan', '账': 'zhang', '租': 'zu', '水': 'shui', '费': 'fei',
  '核': 'he', '销': 'xiao', '退': 'tui', '款': 'kuan', '售': 'shou', '后': 'hou', '换': 'huan', '货': 'huo',
  '请': 'qing', '假': 'jia', '群': 'qun', '聊': 'liao', '话': 'hua', '联': 'lian', '系': 'xi', '址': 'zhi',
  '中': 'zhong', '华': 'hua', '商': 'shang', '圈': 'quan', '室': 'shi',
  '白': 'bai', '红': 'hong', '绿': 'lv', '蓝': 'lan', '金': 'jin', '暖': 'nuan', '冷': 'leng', '烫': 'tang',
  '一': 'yi', '二': 'er', '三': 'san', '四': 'si', '五': 'wu', '七': 'qi', '八': 'ba', '九': 'jiu',
  '十': 'shi', '百': 'bai', '千': 'qian', '个': 'ge', '是': 'shi', '不': 'bu', '在': 'zai', '到': 'dao',
  '从': 'cong', '和': 'he', '与': 'yu', '里': 'li', '外': 'wai', '内': 'nei', '左': 'zuo', '右': 'you',
  '前': 'qian', '时': 'shi', '分': 'fen', '秒': 'miao', '次': 'ci', '张': 'zhang', '条': 'tiao', '本': 'ben',
};

const PINYIN_POLYPHONE_ENTRIES: Record<string, string[]> = {
  '重': ['zhong', 'chong'],
  '长': ['chang', 'zhang'],
  '行': ['hang', 'xing'],
  '乐': ['le', 'yue'],
  '调': ['diao', 'tiao'],
  '便': ['bian', 'pian'],
  '朝': ['chao', 'zhao'],
  '藏': ['cang', 'zang'],
  '单': ['dan', 'shan'],
  '区': ['qu', 'ou'],
  '会': ['hui', 'kuai'],
  '解': ['jie', 'xie'],
  '参': ['can', 'shen'],
  '度': ['du', 'duo'],
  '宿': ['su', 'xiu'],
  '校': ['xiao', 'jiao'],
  '率': ['lv', 'lu', 'shuai'],
  '还': ['hai', 'huan'],
  '得': ['de', 'dei'],
  '数': ['shu', 'shuo'],
  '差': ['cha', 'chai'],
  '传': ['chuan', 'zhuan'],
  '省': ['sheng', 'xing'],
};

const NL_TIME_PHRASES: string[] = [
  '上个月', '这个月', '近30天', '近7天', '昨天', '今天', '本周', '这周', '上周', '本月', '上月', '去年',
];

const CATEGORY_ALIASES: Record<string, MemoryCategory> = {
  'coupon': 'coupon',
  '券': 'coupon',
  '团购': 'coupon',
  '优惠券': 'coupon',
  'dining': 'dining',
  'food': 'dining',
  '探店': 'dining',
  '餐厅': 'dining',
  '吃': 'dining',
  '美食': 'dining',
  'parking': 'parking',
  '车位': 'parking',
  '停车': 'parking',
  'pickup': 'pickup',
  '快递': 'pickup',
  '取件': 'pickup',
  'notice': 'notice',
  '通知': 'notice',
  '提醒': 'notice',
  'order': 'order',
  '订单': 'order',
  '购物': 'order',
  'reference': 'reference',
  '装修': 'reference',
  '参考': 'reference',
  'travel': 'travel',
  '攻略': 'travel',
  '旅游': 'travel',
  'medical': 'medical',
  '复查': 'medical',
  '医院': 'medical',
  'ticket': 'ticket',
  '门票': 'ticket',
  '演出': 'ticket',
  'recipe': 'recipe',
  '菜谱': 'recipe',
  '食谱': 'recipe',
};

/**
 * Clean-room text search utilities for HarmonyOS NEXT:
 * - OCR-space-tolerant folding with UTF-16 offset map for exact highlighting
 * - Structured inline & natural-language query parser with conflict detection
 * - Lightweight Pinyin full/initial/prefix/polyphone matching
 * - Highlighted excerpt builder for ArkUI Span rendering
 */
export class TextSearchToolkit {
  private static isHanCode(code: number): boolean {
    return code >= 0x4e00 && code <= 0x9fff;
  }

  private static isWhitespace(ch: string): boolean {
    return ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r' || ch === '\u00a0' || ch === '\u3000';
  }

  private static isAsciiAlphaNum(code: number): boolean {
    return (code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
  }

  static foldTextWithOffsets(text: string): FoldedTextResult {
    let folded: string = '';
    const offsets: number[] = [];
    let pendingSpacePos: number = -1;
    let prevCharCode: number = 0;

    for (let i: number = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      const code: number = text.charCodeAt(i);
      if (TextSearchToolkit.isWhitespace(ch)) {
        if (prevCharCode !== 0 && pendingSpacePos < 0) {
          pendingSpacePos = i;
        }
        continue;
      }
      if (pendingSpacePos >= 0) {
        const dropGap: boolean =
          TextSearchToolkit.isHanCode(prevCharCode) && TextSearchToolkit.isHanCode(code);
        if (!dropGap) {
          folded += ' ';
          offsets.push(pendingSpacePos);
        }
        pendingSpacePos = -1;
      }
      const lower: string = ch.toLowerCase();
      for (let k: number = 0; k < lower.length; k++) {
        folded += lower.charAt(k);
        offsets.push(i);
      }
      prevCharCode = code;
    }

    offsets.push(text.length);
    return { folded, offsets };
  }

  private static mergeSpans(spans: TextMatchSpan[]): TextMatchSpan[] {
    if (spans.length <= 1) {
      return spans;
    }
    const sorted: TextMatchSpan[] = spans.slice();
    sorted.sort((a: TextMatchSpan, b: TextMatchSpan): number => {
      if (a.start !== b.start) {
        return a.start - b.start;
      }
      return a.end - b.end;
    });
    const merged: TextMatchSpan[] = [sorted[0]];
    for (let i: number = 1; i < sorted.length; i++) {
      const cur: TextMatchSpan = sorted[i];
      const last: TextMatchSpan = merged[merged.length - 1];
      if (cur.start <= last.end) {
        if (cur.end > last.end) {
          last.end = cur.end;
        }
      } else {
        merged.push(cur);
      }
    }
    return merged;
  }

  private static getCharSyllables(ch: string): string[] {
    const poly: string[] | undefined = PINYIN_POLYPHONE_ENTRIES[ch];
    if (poly !== undefined) {
      return poly;
    }
    const single: string | undefined = PINYIN_SINGLE_ENTRIES[ch];
    if (single === undefined) {
      return [];
    }
    if (single.includes('v')) {
      return [single, single.split('v').join('u')];
    }
    return [single];
  }

  private static normalizeAsciiQuery(query: string): string {
    let out: string = '';
    for (let i: number = 0; i < query.length; i++) {
      const ch: string = query.charAt(i);
      if (TextSearchToolkit.isWhitespace(ch)) {
        continue;
      }
      const code: number = query.charCodeAt(i);
      if (!TextSearchToolkit.isAsciiAlphaNum(code)) {
        return '';
      }
      out += ch.toLowerCase();
    }
    return out;
  }

  private static tokenizePinyin(text: string): PinyinUnit[] {
    const units: PinyinUnit[] = [];
    for (let i: number = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      const code: number = text.charCodeAt(i);
      if (TextSearchToolkit.isHanCode(code)) {
        units.push({
          start: i,
          end: i + 1,
          syllables: TextSearchToolkit.getCharSyllables(ch),
          isHan: true,
        });
      } else if (TextSearchToolkit.isAsciiAlphaNum(code)) {
        units.push({
          start: i,
          end: i + 1,
          syllables: [ch.toLowerCase()],
          isHan: false,
        });
      }
    }
    return units;
  }

  private static matchPinyinDfs(
    units: PinyinUnit[],
    aq: string,
    ui: number,
    qi: number,
    failed: Set<string>
  ): number {
    if (qi === aq.length) {
      return ui;
    }
    if (ui >= units.length) {
      return -1;
    }
    const key: string = `${ui}:${qi}`;
    if (failed.has(key)) {
      return -1;
    }
    const unit: PinyinUnit = units[ui];
    const rem: string = aq.slice(qi);
    for (let i: number = 0; i < unit.syllables.length; i++) {
      const syl: string = unit.syllables[i];
      if (syl.length === 0) {
        continue;
      }
      if (syl.length > 1 && rem.startsWith(syl)) {
        const endFull: number = TextSearchToolkit.matchPinyinDfs(
          units,
          aq,
          ui + 1,
          qi + syl.length,
          failed
        );
        if (endFull > 0) {
          return endFull;
        }
      }
      if (rem.charAt(0) === syl.charAt(0)) {
        const endInit: number = TextSearchToolkit.matchPinyinDfs(
          units,
          aq,
          ui + 1,
          qi + 1,
          failed
        );
        if (endInit > 0) {
          return endInit;
        }
      }
      if (unit.isHan && rem.length < syl.length && syl.startsWith(rem)) {
        return ui + 1;
      }
    }
    failed.add(key);
    return -1;
  }

  static matchPinyinQuery(text: string, query: string): PinyinMatchResult {
    const empty: PinyinMatchResult = { matched: false, rank: 99, spans: [] };
    const aq: string = TextSearchToolkit.normalizeAsciiQuery(query);
    if (aq.length === 0 || text.length === 0) {
      return empty;
    }
    const units: PinyinUnit[] = TextSearchToolkit.tokenizePinyin(text);
    let hasHan: boolean = false;
    for (let i: number = 0; i < units.length; i++) {
      if (units[i].isHan && units[i].syllables.length > 0) {
        hasHan = true;
        break;
      }
    }
    if (!hasHan || units.length === 0 || units.length > 160) {
      return empty;
    }

    const maxStart: number = aq.length === 1 ? 1 : units.length;
    for (let startIdx: number = 0; startIdx < maxStart; startIdx++) {
      if (units[startIdx].syllables.length === 0) {
        continue;
      }
      const failed: Set<string> = new Set<string>();
      const endIdx: number = TextSearchToolkit.matchPinyinDfs(units, aq, startIdx, 0, failed);
      if (endIdx > startIdx) {
        const span: TextMatchSpan = {
          start: units[startIdx].start,
          end: units[endIdx - 1].end,
        };
        const rank: number =
          startIdx === 0 && endIdx === units.length ? 0 : (startIdx === 0 ? 1 : 2);
        return { matched: true, rank, spans: [span] };
      }
    }
    return empty;
  }

  private static resolveTimeToken(tokenLower: string, nowMs: number): TimeWindowSpec | null {
    const now: Date = new Date(nowMs);
    const startOfToday: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const startOfTomorrow: number = startOfToday + DAY_MS;

    if (tokenLower === 'today' || tokenLower === '今天') {
      return { afterMs: startOfToday, beforeMs: startOfTomorrow, label: '今天' };
    }
    if (tokenLower === 'yesterday' || tokenLower === '昨天') {
      return { afterMs: startOfToday - DAY_MS, beforeMs: startOfToday, label: '昨天' };
    }
    if (tokenLower === 'week' || tokenLower === '本周' || tokenLower === '这周') {
      const offset: number = (now.getDay() + 6) % 7;
      const mon: number = startOfToday - offset * DAY_MS;
      return { afterMs: mon, beforeMs: mon + 7 * DAY_MS, label: '本周' };
    }
    if (tokenLower === '上周') {
      const offsetPrev: number = (now.getDay() + 6) % 7;
      const thisMon: number = startOfToday - offsetPrev * DAY_MS;
      return { afterMs: thisMon - 7 * DAY_MS, beforeMs: thisMon, label: '上周' };
    }
    if (tokenLower === 'month' || tokenLower === '本月' || tokenLower === '这个月') {
      const first: number = new Date(now.getFullYear(), now.getMonth(), 1).getTime();
      const next: number = new Date(now.getFullYear(), now.getMonth() + 1, 1).getTime();
      return { afterMs: first, beforeMs: next, label: '本月' };
    }
    if (tokenLower === '上个月' || tokenLower === '上月') {
      const prevMonth: number = new Date(now.getFullYear(), now.getMonth() - 1, 1).getTime();
      const currMonth: number = new Date(now.getFullYear(), now.getMonth(), 1).getTime();
      return { afterMs: prevMonth, beforeMs: currMonth, label: '上个月' };
    }
    if (tokenLower === '去年') {
      const prevYear: number = new Date(now.getFullYear() - 1, 0, 1).getTime();
      const currYear: number = new Date(now.getFullYear(), 0, 1).getTime();
      return { afterMs: prevYear, beforeMs: currYear, label: '去年' };
    }
    if (tokenLower === '7d' || tokenLower === '近7天') {
      return { afterMs: nowMs - 7 * DAY_MS, beforeMs: nowMs + DAY_MS, label: '近7天' };
    }
    if (tokenLower === '30d' || tokenLower === '近30天') {
      return { afterMs: nowMs - 30 * DAY_MS, beforeMs: nowMs + DAY_MS, label: '近30天' };
    }
    return null;
  }

  static parseSearchQuery(raw: string, nowMs: number = Date.now()): ParsedSearchQuery {
    const parsed: ParsedSearchQuery = {
      raw,
      freeText: '',
      category: '',
      spaceHint: '',
      privacyFilter: '',
      includeArchived: false,
      timeLabel: '',
      afterMs: 0,
      beforeMs: 0,
      activeFilters: [],
      conflict: false,
    };

    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return parsed;
    }

    const tokens: string[] = trimmed.split(/\s+/);
    const kept: string[] = [];

    const applyTime = (tw: TimeWindowSpec): void => {
      const nextAfter: number = parsed.afterMs === 0 ? tw.afterMs : Math.max(parsed.afterMs, tw.afterMs);
      const nextBefore: number = parsed.beforeMs === 0 ? tw.beforeMs : Math.min(parsed.beforeMs, tw.beforeMs);
      parsed.afterMs = nextAfter;
      parsed.beforeMs = nextBefore;
      parsed.timeLabel = tw.label;
      parsed.activeFilters.push(`时间:${tw.label}`);
      if (nextAfter >= nextBefore) {
        parsed.conflict = true;
      }
    };

    for (let i: number = 0; i < tokens.length; i++) {
      const tok: string = tokens[i];
      const lower: string = tok.toLowerCase();

      // 1. Prefix filters with ASCII ':' or full-width '：'
      const asciiColon: number = tok.indexOf(':');
      const fullColon: number = tok.indexOf('：');
      let colonIdx: number = -1;
      if (asciiColon > 0 && fullColon > 0) {
        colonIdx = Math.min(asciiColon, fullColon);
      } else if (asciiColon > 0) {
        colonIdx = asciiColon;
      } else if (fullColon > 0) {
        colonIdx = fullColon;
      }

      if (colonIdx > 0) {
        const prefix: string = tok.slice(0, colonIdx).toLowerCase();
        const rawPrefix: string = tok.slice(0, colonIdx);
        const rest: string = tok.slice(colonIdx + 1).trim();

        if (prefix === 'archived' || prefix === '归档' || prefix === '已用完') {
          parsed.includeArchived = true;
          parsed.activeFilters.push('包含归档');
          if (rest.length > 0) {
            kept.push(rest);
          }
          continue;
        }
        if (prefix === 'private' || prefix === '私密' || prefix === '仅本机') {
          if (parsed.privacyFilter !== '' && parsed.privacyFilter !== 'local_only') {
            parsed.conflict = true;
          } else {
            parsed.privacyFilter = 'local_only';
            parsed.activeFilters.push('仅本机');
          }
          if (rest.length > 0) {
            kept.push(rest);
          }
          continue;
        }
        if ((prefix === 'in' || prefix === '空间' || prefix === '在') && rest.length > 0) {
          if (parsed.spaceHint.length > 0 && parsed.spaceHint.toLowerCase() !== rest.toLowerCase()) {
            parsed.conflict = true;
          } else {
            parsed.spaceHint = rest;
            parsed.activeFilters.push(`空间:${rest}`);
          }
          continue;
        }
        if (prefix === 'date' || prefix === 'time' || prefix === '时间') {
          const twPref: TimeWindowSpec | null = TextSearchToolkit.resolveTimeToken(rest.toLowerCase(), nowMs);
          if (twPref !== null) {
            applyTime(twPref);
            continue;
          }
        }
        const mappedCat: MemoryCategory | undefined = CATEGORY_ALIASES[prefix];
        if (mappedCat !== undefined) {
          if (parsed.category !== '' && parsed.category !== mappedCat) {
            parsed.conflict = true;
          } else {
            parsed.category = mappedCat;
            parsed.activeFilters.push(`类型:${rawPrefix}`);
          }
          if (rest.length > 0) {
            kept.push(rest);
          }
          continue;
        }
      }

      // 2. Standalone time window token
      const exactTw: TimeWindowSpec | null = TextSearchToolkit.resolveTimeToken(lower, nowMs);
      if (exactTw !== null) {
        applyTime(exactTw);
        continue;
      }

      // 3. Embedded Chinese NL time phrase (e.g. "上个月杭州烧烤店")
      let remaining: string = tok;
      for (let p: number = 0; p < NL_TIME_PHRASES.length; p++) {
        const phrase: string = NL_TIME_PHRASES[p];
        if (remaining.includes(phrase)) {
          const twNl: TimeWindowSpec | null = TextSearchToolkit.resolveTimeToken(phrase, nowMs);
          if (twNl !== null) {
            applyTime(twNl);
            remaining = remaining.split(phrase).join(' ').trim();
          }
        }
      }
      if (remaining.length > 0) {
        kept.push(remaining);
      }
    }

    parsed.freeText = kept.join(' ').trim();
    return parsed;
  }

  private static inferCardTimestampMs(card: MemoryCard, nowMs: number): number {
    if (card.capturedAt !== undefined && card.capturedAt.length > 0) {
      const normalized: string = card.capturedAt.replace(' ', 'T');
      const parsedMs: number = Date.parse(normalized);
      if (!isNaN(parsedMs)) {
        return parsedMs;
      }
    }
    const label: string = card.updatedAtLabel;
    if (label.includes('刚刚') || label.includes('小时前') || label.includes('分钟前') || label.includes('今天')) {
      return nowMs;
    }
    if (label.includes('昨天')) {
      return nowMs - DAY_MS;
    }
    if (label.includes('周一') || label.includes('周二') || label.includes('周三') ||
        label.includes('周四') || label.includes('周五') || label.includes('周六') || label.includes('周日')) {
      return nowMs - 3 * DAY_MS;
    }
    return 0;
  }

  static matchesTimeWindow(
    card: MemoryCard,
    afterMs: number,
    beforeMs: number,
    nowMs: number = Date.now()
  ): boolean {
    if (afterMs === 0 && beforeMs === 0) {
      return true;
    }
    const ts: number = TextSearchToolkit.inferCardTimestampMs(card, nowMs);
    if (ts === 0) {
      return false;
    }
    if (afterMs !== 0 && ts < afterMs) {
      return false;
    }
    if (beforeMs !== 0 && ts >= beforeMs) {
      return false;
    }
    return true;
  }

  static findMatchSpans(text: string, query: string): TextMatchSpan[] {
    if (text.length === 0 || query.trim().length === 0) {
      return [];
    }
    const parsed: ParsedSearchQuery = TextSearchToolkit.parseSearchQuery(query);
    const targetQuery: string = parsed.freeText.length > 0 ? parsed.freeText : query.trim();
    const qFold: string = TextSearchToolkit.foldTextWithOffsets(targetQuery).folded;
    if (qFold.length === 0) {
      return [];
    }

    const srcFoldRes: FoldedTextResult = TextSearchToolkit.foldTextWithOffsets(text);
    const srcFold: string = srcFoldRes.folded;
    const offsets: number[] = srcFoldRes.offsets;
    const rawSpans: TextMatchSpan[] = [];

    let from: number = 0;
    while (from < srcFold.length) {
      const idx: number = srcFold.indexOf(qFold, from);
      if (idx < 0) {
        break;
      }
      const start: number = offsets[idx];
      const end: number = offsets[idx + qFold.length];
      if (end > start) {
        rawSpans.push({ start, end });
      }
      from = idx + Math.max(1, qFold.length);
    }

    if (rawSpans.length > 0) {
      return TextSearchToolkit.mergeSpans(rawSpans);
    }

    const py: PinyinMatchResult = TextSearchToolkit.matchPinyinQuery(text, targetQuery);
    if (py.matched) {
      return py.spans;
    }
    return [];
  }

  static splitHighlightSegments(text: string, query: string): TextHighlightSegment[] {
    if (text.length === 0) {
      return [];
    }
    const spans: TextMatchSpan[] = TextSearchToolkit.findMatchSpans(text, query);
    if (spans.length === 0) {
      return [{ text, highlighted: false }];
    }
    const segments: TextHighlightSegment[] = [];
    let cursor: number = 0;
    for (let i: number = 0; i < spans.length; i++) {
      const s: TextMatchSpan = spans[i];
      if (s.start > cursor) {
        segments.push({ text: text.slice(cursor, s.start), highlighted: false });
      }
      segments.push({ text: text.slice(s.start, s.end), highlighted: true });
      cursor = s.end;
    }
    if (cursor < text.length) {
      segments.push({ text: text.slice(cursor), highlighted: false });
    }
    return segments;
  }

  static buildHighlightedExcerpt(
    text: string,
    query: string,
    maxLength: number = 64
  ): ExcerptResult {
    const cleaned: string = text.trim();
    if (cleaned.length === 0) {
      return { excerpt: '', segments: [] };
    }
    if (cleaned.length <= maxLength) {
      return {
        excerpt: cleaned,
        segments: TextSearchToolkit.splitHighlightSegments(cleaned, query),
      };
    }

    const spans: TextMatchSpan[] = TextSearchToolkit.findMatchSpans(cleaned, query);
    let winStart: number = 0;
    if (spans.length > 0) {
      const first: TextMatchSpan = spans[0];
      const matchWidth: number = first.end - first.start;
      const effectiveMax: number = Math.max(maxLength, matchWidth + 8);
      winStart = Math.max(
        0,
        Math.min(
          first.start - Math.floor((effectiveMax - matchWidth) / 3),
          cleaned.length - effectiveMax
        )
      );
      const winEnd: number = Math.min(cleaned.length, winStart + effectiveMax);
      const prefix: string = winStart > 0 ? '…' : '';
      const suffix: string = winEnd < cleaned.length ? '…' : '';
      const snippet: string = `${prefix}${cleaned.slice(winStart, winEnd)}${suffix}`;
      return {
        excerpt: snippet,
        segments: TextSearchToolkit.splitHighlightSegments(snippet, query),
      };
    }

    const head: string = `${cleaned.slice(0, maxLength)}…`;
    return {
      excerpt: head,
      segments: [{ text: head, highlighted: false }],
    };
  }
}
