import { MemoryCard, MemoryLifecycleConst } from '../../model/MemoraModels';
import {
  ExcerptResult,
  ParsedSearchQuery,
  PinyinMatchResult,
  TextSearchToolkit,
} from './TextSearchToolkit';

export type RecallMatchKind =
  | 'filter'
  | 'deadline'
  | 'parking'
  | 'code_voucher'
  | 'lexical'
  | 'pinyin'
  | 'semantic';

export interface ScoredRecallCandidate {
  card: MemoryCard;
  score: number;
  matchPercent: number;
  matchSource: string;
  matchedExcerpt: string;
  isSemantic?: boolean;
  matchKind?: RecallMatchKind;
  accessibleMatchLabel?: string;
}

export interface SmartSearchAnswer {
  headline: string;
  detail: string;
  matchedCards: MemoryCard[];
  candidates: ScoredRecallCandidate[];
  isHighConfidence: boolean;
  activeFilters: string[];
}

export interface CompiledMemoryDoc {
  memoryId: string;
  syncVersion: number;
  titleNoteRaw: string;
  locationRaw: string;
  tagsRaw: string;
  ocrRaw: string;
  combinedSearchRaw: string;
  spaceNameFold: string;
  titleNoteFold: string;
  locationFold: string;
  tagsFold: string;
  ocrFold: string;
  combinedSearchFold: string;
}

const MAX_INDEX_ENTRIES: number = 512;

/**
 * Bounded LRU pre-folded search document index keyed by (memoryId, syncVersion).
 * Eliminates 5x per-card CJK/Unicode folding & string concatenation per search keystroke.
 */
export class MemorySearchIndex {
  private static docCache: Map<string, CompiledMemoryDoc> = new Map<string, CompiledMemoryDoc>();

  static compile(card: MemoryCard): CompiledMemoryDoc {
    const cached: CompiledMemoryDoc | undefined = MemorySearchIndex.docCache.get(card.memoryId);
    if (cached !== undefined && cached.syncVersion === card.syncVersion) {
      MemorySearchIndex.docCache.delete(card.memoryId);
      MemorySearchIndex.docCache.set(card.memoryId, cached);
      return cached;
    }

    const titleNoteRaw: string = `${card.title} ${card.userNote}`.trim();
    const locationRaw: string =
      `${card.location?.locationName ?? ''} ${card.location?.businessDistrict ?? ''} ${card.location?.fullAddress ?? ''} ${card.spaceName}`.trim();
    const tagsRaw: string = [
      card.aiFields?.implicitTags ? card.aiFields.implicitTags.join(' ') : '',
      card.aiFields?.amountPaid ?? '',
      card.aiFields?.pickupOrVoucherCode ?? '',
      card.aiFields?.phoneNumber ?? '',
      card.capturedTimeLabel ?? '',
    ].join(' ').trim();
    const ocrRaw: string = card.ocrText;
    const combinedSearchRaw: string = `${titleNoteRaw} ${ocrRaw} ${locationRaw} ${tagsRaw}`.trim();

    const spaceNameFold: string = TextSearchToolkit.foldTextWithOffsets(card.spaceName).folded;
    const titleNoteFold: string = TextSearchToolkit.foldTextWithOffsets(titleNoteRaw).folded;
    const locationFold: string = TextSearchToolkit.foldTextWithOffsets(locationRaw).folded;
    const tagsFold: string = TextSearchToolkit.foldTextWithOffsets(tagsRaw).folded;
    const ocrFold: string = TextSearchToolkit.foldTextWithOffsets(ocrRaw).folded;
    const combinedSearchFold: string = `${titleNoteFold} ${ocrFold} ${locationFold} ${tagsFold}`.trim();

    const compiled: CompiledMemoryDoc = {
      memoryId: card.memoryId,
      syncVersion: card.syncVersion,
      titleNoteRaw,
      locationRaw,
      tagsRaw,
      ocrRaw,
      combinedSearchRaw,
      spaceNameFold,
      titleNoteFold,
      locationFold,
      tagsFold,
      ocrFold,
      combinedSearchFold,
    };

    if (MemorySearchIndex.docCache.size >= MAX_INDEX_ENTRIES) {
      const oldestKey: string | undefined = MemorySearchIndex.docCache.keys().next().value;
      if (oldestKey !== undefined) {
        MemorySearchIndex.docCache.delete(oldestKey);
      }
    }
    MemorySearchIndex.docCache.set(card.memoryId, compiled);
    return compiled;
  }

  static evict(memoryId: string): void {
    MemorySearchIndex.docCache.delete(memoryId);
  }

  static clear(): void {
    MemorySearchIndex.docCache.clear();
  }
}

export interface RecallIntentStrategy {
  readonly id: string;
  matches(foldedQuery: string): boolean;
  evaluate(
    pool: MemoryCard[],
    effectiveQuery: string,
    foldedQuery: string,
    activeFilters: string[]
  ): SmartSearchAnswer | null;
}

interface ScoredCard {
  card: MemoryCard;
  score: number;
  tier: number;
  archivedPenalty: number;
  frecency: number;
  matchSource: string;
  matchedExcerpt: string;
  matchKind: RecallMatchKind;
}

const EXPLICIT_SAVE_VERBS: string[] = [
  '帮我记', '记一下', '记住', '记下来', '存一下', '保存', '提醒我', '别忘了', '记得', '记个',
];

const EXPLICIT_ASK_VERBS: string[] = [
  '帮我找', '帮我查', '找一下', '查一下', '搜一下', '翻一下', '看看我', '找找', '查查', '搜搜',
];

const EXPLICIT_QUESTIONS: string[] = [
  '？', '?', '在哪', '哪里', '停哪', '叫什么', '是什么', '多少钱', '多少',
  '几个', '有哪些', '什么时候', '几点', '哪家', '怎么去', '有没有', '是不是',
  '快到期', '快过期', '到期了吗', '过保了吗',
];

const PAST_ANCHORS: string[] = [
  '上次', '之前', '上个月', '去年', '存的', '收藏的',
];

const NEW_FACT_KEYWORDS: string[] = [
  '停在', '很好吃', '太好吃', '明天去', '后天去', '周末去', '周五去', '想去', '想吃',
];

const BARE_RECALL_TERMS: string[] = ['取件码', '快递码', '停车位', '车位', '券码'];

const DEADLINE_KEYWORDS: string[] = ['到期', '快过', '截止', '预约', '待办', '提醒', '复查'];

const PARKING_KEYWORDS: string[] = ['车停', '车位', '停车', '找车'];

const CODE_VOUCHER_KEYWORDS: string[] = ['取件码', '快递码', '券码', '核销码'];

const STOP_WORDS: string[] = [
  '朋友', '推荐', '那家', '什么', '叫什么', '有哪些', '多少钱', '多少', '在哪', '哪里',
  '时候', '事情', '之前', '我的', '我', '的', '了', '吗', '呢', '？', '?', '，', '。',
];

const SYNONYM_MAP: Record<string, string[]> = {
  '烧烤': ['烧肉', '烤肉', '炭火'],
  '烤肉': ['烧肉', '炭火'],
  '杭州': ['西湖', '上城', '拱墅'],
  '吃饭': ['聚餐', '烧肉', '餐厅', '双人餐'],
  '聚会': ['聚餐', '包间'],
  '快递': ['取件', '驿站', '菜鸟'],
  '桌子': ['书桌', '原木', '家具'],
  '装修': ['书桌', '家居', '物业'],
  '多少钱': ['198', '实付', '元', '¥'],
};

const PICKUP_CODE_REGEX: RegExp = /\b\d{1,3}-\d{1,3}-\d{2,5}\b/;
const PARKING_SLOT_REGEX: RegExp = /[bf负][1-4层]?\s*[-—·]?\s*[a-z区]?\s*\d{2,4}/i;

function containsAnyKeyword(text: string, keywords: string[]): boolean {
  for (let i: number = 0; i < keywords.length; i++) {
    if (text.includes(keywords[i])) {
      return true;
    }
  }
  return false;
}

class DeadlineRecallStrategy implements RecallIntentStrategy {
  readonly id: string = 'deadline';

  matches(foldedQuery: string): boolean {
    return containsAnyKeyword(foldedQuery, DEADLINE_KEYWORDS);
  }

  evaluate(
    pool: MemoryCard[],
    effectiveQuery: string,
    _foldedQuery: string,
    activeFilters: string[]
  ): SmartSearchAnswer | null {
    const dueCards: MemoryCard[] = pool.filter(
      (m: MemoryCard) =>
        (m.urgencyBadge !== undefined && m.urgencyBadge.length > 0) ||
        m.category === 'coupon' ||
        m.category === 'notice' ||
        m.category === 'medical' ||
        m.category === 'ticket'
    );
    if (dueCards.length === 0) {
      return null;
    }
    const titles: string = dueCards
      .slice(0, 2)
      .map((c: MemoryCard) => `《${c.title}》(${c.urgencyBadge ?? '待处理'})`)
      .join('、');
    return {
      headline: `为你找到 ${dueCards.length} 条临近待处理记忆`,
      detail: `最紧迫的是 ${titles}，建议优先处理。`,
      matchedCards: dueCards,
      candidates: MemoryRecallEngine.buildSequentialCandidates(
        dueCards,
        12,
        2,
        96,
        9,
        68,
        '期限提醒',
        'deadline',
        effectiveQuery
      ),
      isHighConfidence: dueCards.length === 1,
      activeFilters,
    };
  }
}

class ParkingRecallStrategy implements RecallIntentStrategy {
  readonly id: string = 'parking';

  matches(foldedQuery: string): boolean {
    return containsAnyKeyword(foldedQuery, PARKING_KEYWORDS);
  }

  evaluate(
    pool: MemoryCard[],
    effectiveQuery: string,
    _foldedQuery: string,
    activeFilters: string[]
  ): SmartSearchAnswer | null {
    const parkCards: MemoryCard[] = pool.filter(
      (m: MemoryCard) =>
        m.category === 'parking' || m.title.includes('车位') || m.userNote.includes('停车')
    );
    if (parkCards.length === 0) {
      return null;
    }
    const latest: MemoryCard = parkCards[0];
    return {
      headline: `最近停车记录：${latest.title}`,
      detail: latest.location !== undefined
        ? `位于 ${latest.location.locationName} · ${latest.userNote}`
        : latest.userNote,
      matchedCards: parkCards,
      candidates: MemoryRecallEngine.buildSequentialCandidates(
        parkCards,
        15,
        3,
        98,
        10,
        72,
        '停车定位',
        'parking',
        effectiveQuery
      ),
      isHighConfidence: true,
      activeFilters,
    };
  }
}

class CodeVoucherRecallStrategy implements RecallIntentStrategy {
  readonly id: string = 'code_voucher';

  matches(foldedQuery: string): boolean {
    return containsAnyKeyword(foldedQuery, CODE_VOUCHER_KEYWORDS);
  }

  evaluate(
    pool: MemoryCard[],
    effectiveQuery: string,
    foldedQuery: string,
    activeFilters: string[]
  ): SmartSearchAnswer | null {
    const wantsVoucher: boolean = foldedQuery.includes('券码') || foldedQuery.includes('核销');
    const codeCards: MemoryCard[] = pool.filter((m: MemoryCard) => {
      if (m.category === 'parking') {
        return false;
      }
      const code: string | undefined = m.aiFields?.pickupOrVoucherCode;
      const hasCode: boolean = code !== undefined && code.length > 0;
      if (wantsVoucher) {
        return m.category === 'coupon' || (hasCode && m.category !== 'pickup');
      }
      return m.category === 'pickup' || hasCode;
    });
    if (codeCards.length === 0) {
      return null;
    }
    codeCards.sort((a: MemoryCard, b: MemoryCard): number => {
      const boostA: number = wantsVoucher
        ? (a.category === 'coupon' ? 1 : 0)
        : (a.category === 'pickup' ? 1 : 0);
      const boostB: number = wantsVoucher
        ? (b.category === 'coupon' ? 1 : 0)
        : (b.category === 'pickup' ? 1 : 0);
      if (boostA !== boostB) {
        return boostB - boostA;
      }
      return b.syncVersion - a.syncVersion;
    });
    const primary: MemoryCard = codeCards[0];
    const codeVal: string = primary.aiFields?.pickupOrVoucherCode ?? '';
    const codeSuffix: string = codeVal.length > 0 ? `：${codeVal}` : '';
    const placeDetail: string =
      primary.location !== undefined ? `地点：${primary.location.locationName} · ` : '';
    return {
      headline: `凭证号码（${primary.title}）${codeSuffix}`,
      detail: `${placeDetail}${primary.userNote}`,
      matchedCards: codeCards,
      candidates: MemoryRecallEngine.buildSequentialCandidates(
        codeCards,
        16,
        3,
        98,
        9,
        72,
        '凭证取件',
        'code_voucher',
        effectiveQuery
      ),
      isHighConfidence: codeCards.length === 1 || primary.category === 'pickup',
      activeFilters,
    };
  }
}

/**
 * Natural-language voice intent classifier (SAVE vs ASK) and hybrid recall ranker.
 * Uses pre-folded MemorySearchIndex and pluggable RecallIntentStrategy registry.
 */
export class MemoryRecallEngine {
  private static customStrategies: RecallIntentStrategy[] = [];
  private static readonly builtInStrategies: RecallIntentStrategy[] = [
    new DeadlineRecallStrategy(),
    new ParkingRecallStrategy(),
    new CodeVoucherRecallStrategy(),
  ];

  static registerStrategy(strategy: RecallIntentStrategy): void {
    const filtered: RecallIntentStrategy[] = MemoryRecallEngine.customStrategies.filter(
      (s: RecallIntentStrategy) => s.id !== strategy.id
    );
    filtered.unshift(strategy);
    MemoryRecallEngine.customStrategies = filtered;
  }

  static unregisterStrategy(strategyId: string): void {
    MemoryRecallEngine.customStrategies = MemoryRecallEngine.customStrategies.filter(
      (s: RecallIntentStrategy) => s.id !== strategyId
    );
  }

  static formatAccessibleMatchLabel(
    matchSource: string,
    matchKind?: RecallMatchKind,
    isSemantic?: boolean
  ): string {
    if (isSemantic === true) {
      return `◈ ${matchSource} · 补充`;
    }
    if (matchSource.length === 0) {
      return '';
    }
    if (matchKind === 'deadline') {
      return `⏰ ${matchSource}`;
    }
    if (matchKind === 'parking') {
      return `🅿 ${matchSource}`;
    }
    if (matchKind === 'code_voucher') {
      return `🔑 ${matchSource}`;
    }
    if (matchKind === 'pinyin') {
      return `拼 ${matchSource}`;
    }
    return `✦ ${matchSource}`;
  }

  static buildSequentialCandidates(
    cards: MemoryCard[],
    baseScore: number,
    scoreStep: number,
    basePct: number,
    pctStep: number,
    minPct: number,
    matchSource: string,
    matchKind: RecallMatchKind,
    query: string
  ): ScoredRecallCandidate[] {
    const result: ScoredRecallCandidate[] = [];
    const label: string = MemoryRecallEngine.formatAccessibleMatchLabel(matchSource, matchKind, false);
    for (let i: number = 0; i < cards.length; i++) {
      const card: MemoryCard = cards[i];
      const previewSource: string = card.userNote.length > 0 ? card.userNote : card.ocrText;
      const excerptRes: ExcerptResult = TextSearchToolkit.buildHighlightedExcerpt(previewSource, query, 56);
      const item: ScoredRecallCandidate = {
        card,
        score: baseScore - i * scoreStep,
        matchPercent: Math.max(minPct, basePct - i * pctStep),
        matchSource,
        matchedExcerpt: excerptRes.excerpt,
        matchKind,
        accessibleMatchLabel: label,
      };
      result.push(item);
    }
    return result;
  }

  private static filterByParsedQuery(
    allMemories: MemoryCard[],
    parsed: ParsedSearchQuery,
    nowMs: number
  ): MemoryCard[] {
    const result: MemoryCard[] = [];
    const spaceHintFold: string = parsed.spaceHint.length > 0
      ? TextSearchToolkit.foldTextWithOffsets(parsed.spaceHint).folded
      : '';

    for (let i: number = 0; i < allMemories.length; i++) {
      const m: MemoryCard = allMemories[i];
      if (m.lifecycle === MemoryLifecycleConst.DELETED) {
        continue;
      }
      if (m.lifecycle === MemoryLifecycleConst.ARCHIVED && !parsed.includeArchived) {
        continue;
      }
      if (parsed.category !== '' && m.category !== parsed.category) {
        continue;
      }
      if (parsed.privacyFilter !== '' && m.privacy !== parsed.privacyFilter) {
        continue;
      }
      if (spaceHintFold.length > 0) {
        const doc: CompiledMemoryDoc = MemorySearchIndex.compile(m);
        if (!doc.spaceNameFold.includes(spaceHintFold)) {
          continue;
        }
      }
      if (!TextSearchToolkit.matchesTimeWindow(m, parsed.afterMs, parsed.beforeMs, nowMs)) {
        continue;
      }
      result.push(m);
    }
    return result;
  }

  static classifyVoiceIntent(sentence: string): 'ask' | 'save' {
    const q: string = sentence.trim().toLowerCase();
    if (q.length === 0) {
      return 'save';
    }

    if (containsAnyKeyword(q, EXPLICIT_SAVE_VERBS)) {
      return 'save';
    }
    if (containsAnyKeyword(q, EXPLICIT_ASK_VERBS)) {
      return 'ask';
    }
    if (containsAnyKeyword(q, EXPLICIT_QUESTIONS)) {
      return 'ask';
    }

    const hasPastAnchor: boolean = containsAnyKeyword(q, PAST_ANCHORS);
    const hasNewFactSignal: boolean =
      PICKUP_CODE_REGEX.test(q) ||
      PARKING_SLOT_REGEX.test(q) ||
      containsAnyKeyword(q, NEW_FACT_KEYWORDS);

    if (hasPastAnchor && !hasNewFactSignal) {
      return 'ask';
    }
    if (BARE_RECALL_TERMS.includes(q) && !hasNewFactSignal) {
      return 'ask';
    }

    return 'save';
  }

  static mergeRecallCandidates(
    lexical: ScoredRecallCandidate[],
    semantic: ScoredRecallCandidate[],
    maxExtra: number = 8
  ): ScoredRecallCandidate[] {
    if (semantic.length === 0 || maxExtra <= 0) {
      return lexical.slice();
    }
    const seen: Set<string> = new Set<string>();
    for (let i: number = 0; i < lexical.length; i++) {
      seen.add(lexical[i].card.memoryId);
    }
    const merged: ScoredRecallCandidate[] = lexical.slice();
    let added: number = 0;
    for (let i: number = 0; i < semantic.length; i++) {
      const cand: ScoredRecallCandidate = semantic[i];
      if (seen.has(cand.card.memoryId)) {
        continue;
      }
      seen.add(cand.card.memoryId);
      const copy: ScoredRecallCandidate = {
        card: cand.card,
        score: cand.score,
        matchPercent: cand.matchPercent,
        matchSource: cand.matchSource,
        matchedExcerpt: cand.matchedExcerpt,
        isSemantic: true,
        matchKind: 'semantic',
        accessibleMatchLabel: MemoryRecallEngine.formatAccessibleMatchLabel(cand.matchSource, 'semantic', true),
      };
      merged.push(copy);
      added += 1;
      if (added >= maxExtra) {
        break;
      }
    }
    return merged;
  }

  static smartSearchMemories(
    query: string,
    allMemories: MemoryCard[],
    frecencyMap?: Map<string, number>
  ): SmartSearchAnswer | null {
    const rawTrimmed: string = query.trim();
    if (rawTrimmed.length === 0) {
      return null;
    }

    const nowMs: number = Date.now();
    const parsed: ParsedSearchQuery = TextSearchToolkit.parseSearchQuery(rawTrimmed, nowMs);
    if (parsed.conflict) {
      return null;
    }

    const pool: MemoryCard[] = MemoryRecallEngine.filterByParsedQuery(allMemories, parsed, nowMs);
    if (pool.length === 0) {
      return null;
    }

    const effectiveQuery: string = parsed.freeText.trim();
    const qFold: string = TextSearchToolkit.foldTextWithOffsets(effectiveQuery).folded;

    // Filter-only query
    if (qFold.length === 0) {
      const sortedPool: MemoryCard[] = pool.slice();
      sortedPool.sort((a: MemoryCard, b: MemoryCard): number => {
        const archA: number = a.lifecycle === MemoryLifecycleConst.ARCHIVED ? 1 : 0;
        const archB: number = b.lifecycle === MemoryLifecycleConst.ARCHIVED ? 1 : 0;
        if (archA !== archB) {
          return archA - archB;
        }
        const fA: number = frecencyMap !== undefined ? (frecencyMap.get(a.memoryId) ?? 0) : 0;
        const fB: number = frecencyMap !== undefined ? (frecencyMap.get(b.memoryId) ?? 0) : 0;
        if (fA !== fB) {
          return fB - fA;
        }
        return b.syncVersion - a.syncVersion;
      });
      const filterDesc: string = parsed.activeFilters.join(' · ');
      return {
        headline: `按条件筛选到 ${sortedPool.length} 条记忆`,
        detail: filterDesc.length > 0 ? `已应用：${filterDesc}` : `共 ${sortedPool.length} 条相关记忆。`,
        matchedCards: sortedPool,
        candidates: MemoryRecallEngine.buildSequentialCandidates(
          sortedPool,
          10,
          1,
          92,
          5,
          60,
          '筛选命中',
          'filter',
          ''
        ),
        isHighConfidence: sortedPool.length === 1,
        activeFilters: parsed.activeFilters,
      };
    }

    // Dispatch registered custom + built-in recall strategies
    for (let i: number = 0; i < MemoryRecallEngine.customStrategies.length; i++) {
      const strategy: RecallIntentStrategy = MemoryRecallEngine.customStrategies[i];
      if (strategy.matches(qFold)) {
        const res: SmartSearchAnswer | null = strategy.evaluate(pool, effectiveQuery, qFold, parsed.activeFilters);
        if (res !== null) {
          return res;
        }
      }
    }
    for (let i: number = 0; i < MemoryRecallEngine.builtInStrategies.length; i++) {
      const strategy: RecallIntentStrategy = MemoryRecallEngine.builtInStrategies[i];
      if (strategy.matches(qFold)) {
        const res: SmartSearchAnswer | null = strategy.evaluate(pool, effectiveQuery, qFold, parsed.activeFilters);
        if (res !== null) {
          return res;
        }
      }
    }

    // Fallback: Tiered pre-folded lexical + bigram + synonym + Pinyin scoring
    const finalTerms: string[] = MemoryRecallEngine.expandQueryTerms(qFold);
    const scored: ScoredCard[] = [];

    for (let i: number = 0; i < pool.length; i++) {
      const m: MemoryCard = pool[i];
      const doc: CompiledMemoryDoc = MemorySearchIndex.compile(m);

      let score: number = 0;
      let tier: number = 3;
      let matchSource: string = '图片文字 OCR';
      let matchKind: RecallMatchKind = 'lexical';
      let excerptSource: string = m.userNote.length > 0 ? m.userNote : doc.ocrRaw;

      if (doc.titleNoteFold.includes(qFold)) {
        score += 24;
        tier = 0;
        matchSource = '标题与备注';
        excerptSource = m.userNote.length > 0 ? m.userNote : m.title;
      } else if (doc.locationFold.includes(qFold)) {
        score += 18;
        tier = 1;
        matchSource = '位置地点';
        excerptSource = doc.locationRaw;
      } else if (doc.tagsFold.includes(qFold)) {
        score += 16;
        tier = 1;
        matchSource = '标签与凭证';
        excerptSource = doc.tagsRaw;
      } else if (doc.ocrFold.includes(qFold)) {
        score += 14;
        tier = 2;
        matchSource = '图片文字 OCR';
        excerptSource = doc.ocrRaw;
      }

      for (let t: number = 0; t < finalTerms.length; t++) {
        const term: string = finalTerms[t];
        const weight: number = term.length >= 2 ? 3 : 1;
        if (doc.titleNoteFold.includes(term)) {
          score += weight * 2;
          if (tier > 0) {
            tier = 0;
            matchSource = '标题与备注';
            excerptSource = m.userNote.length > 0 ? m.userNote : m.title;
          }
        } else if (doc.locationFold.includes(term)) {
          score += weight * 1.5;
          if (tier > 1) {
            tier = 1;
            matchSource = '位置地点';
            excerptSource = doc.locationRaw;
          }
        } else if (doc.tagsFold.includes(term)) {
          score += weight * 1.4;
          if (tier > 1) {
            tier = 1;
            matchSource = '标签与凭证';
            excerptSource = doc.tagsRaw;
          }
        } else if (doc.ocrFold.includes(term)) {
          score += weight;
          if (tier > 2) {
            tier = 2;
            matchSource = '图片文字 OCR';
            excerptSource = doc.ocrRaw;
          }
        }
      }

      if (score === 0) {
        const pyTitle: PinyinMatchResult = TextSearchToolkit.matchPinyinQuery(m.title, effectiveQuery);
        const pyLoc: PinyinMatchResult = pyTitle.matched
          ? pyTitle
          : TextSearchToolkit.matchPinyinQuery(doc.locationRaw, effectiveQuery);
        const pyNote: PinyinMatchResult = (pyTitle.matched || pyLoc.matched)
          ? pyLoc
          : TextSearchToolkit.matchPinyinQuery(m.userNote, effectiveQuery);
        if (pyTitle.matched || pyLoc.matched || pyNote.matched) {
          const rank: number = pyTitle.matched ? pyTitle.rank : (pyLoc.matched ? pyLoc.rank : pyNote.rank);
          score = Math.max(4, 10 - rank * 2);
          tier = pyTitle.matched ? 0 : 1;
          matchSource = '拼音首字母';
          matchKind = 'pinyin';
          excerptSource = pyTitle.matched ? m.title : (pyLoc.matched ? doc.locationRaw : m.userNote);
        }
      }

      if (score > 0) {
        const ex: ExcerptResult = TextSearchToolkit.buildHighlightedExcerpt(
          excerptSource,
          effectiveQuery,
          64
        );
        const frec: number = frecencyMap !== undefined ? (frecencyMap.get(m.memoryId) ?? 0) : 0;
        scored.push({
          card: m,
          score,
          tier,
          archivedPenalty: m.lifecycle === MemoryLifecycleConst.ARCHIVED ? 1 : 0,
          frecency: frec,
          matchSource,
          matchedExcerpt: ex.excerpt,
          matchKind,
        });
      }
    }

    scored.sort((a: ScoredCard, b: ScoredCard): number => {
      if (a.archivedPenalty !== b.archivedPenalty) {
        return a.archivedPenalty - b.archivedPenalty;
      }
      if (a.tier !== b.tier) {
        return a.tier - b.tier;
      }
      if (a.score !== b.score) {
        return b.score - a.score;
      }
      if (a.frecency !== b.frecency) {
        return b.frecency - a.frecency;
      }
      return b.card.syncVersion - a.card.syncVersion;
    });

    if (scored.length === 0) {
      return null;
    }

    const matched: MemoryCard[] = scored.map((s: ScoredCard) => s.card);
    const maxScore: number = scored[0].score;
    const secondScore: number = scored.length > 1 ? scored[1].score : 0;
    const candidates: ScoredRecallCandidate[] = scored.map((s: ScoredCard) => {
      const pct: number = Math.min(99, Math.max(55, Math.round((s.score / Math.max(maxScore, 1)) * 96)));
      const item: ScoredRecallCandidate = {
        card: s.card,
        score: s.score,
        matchPercent: pct,
        matchSource: s.matchSource,
        matchedExcerpt: s.matchedExcerpt,
        matchKind: s.matchKind,
        accessibleMatchLabel: MemoryRecallEngine.formatAccessibleMatchLabel(s.matchSource, s.matchKind, false),
      };
      return item;
    });
    const isHighConf: boolean =
      scored.length === 1 || (maxScore >= 12 && maxScore >= secondScore + 5);

    const top: MemoryCard = matched[0];
    const locBit: string = top.location !== undefined ? `，位置在 ${top.location.locationName}` : '';
    const codeBit: string =
      top.aiFields?.pickupOrVoucherCode !== undefined ? `（码：${top.aiFields.pickupOrVoucherCode}）` : '';
    const amountBit: string =
      top.aiFields?.amountPaid !== undefined ? `（实付 ${top.aiFields.amountPaid}）` : '';

    return {
      headline: `最匹配：《${top.title}》${codeBit}${amountBit}`,
      detail: `你的备注：“${top.userNote}”${locBit}。共找到 ${matched.length} 条相关记忆。`,
      matchedCards: matched,
      candidates,
      isHighConfidence: isHighConf,
      activeFilters: parsed.activeFilters,
    };
  }

  private static expandQueryTerms(qLower: string): string[] {
    let stripped: string = qLower;
    for (let i: number = 0; i < STOP_WORDS.length; i++) {
      stripped = stripped.split(STOP_WORDS[i]).join(' ');
    }

    const baseTokens: string[] = stripped
      .split(/\s+/)
      .filter((t: string) => t.length > 0);
    const seen: Set<string> = new Set<string>();
    for (let i: number = 0; i < baseTokens.length; i++) {
      const tok: string = baseTokens[i];
      seen.add(tok);
      const tokSyns: string[] | undefined = SYNONYM_MAP[tok];
      if (tokSyns !== undefined) {
        for (let s: number = 0; s < tokSyns.length; s++) {
          seen.add(tokSyns[s]);
        }
      }
      if (tok.length >= 3) {
        for (let j: number = 0; j < tok.length - 1; j++) {
          const bigram: string = tok.slice(j, j + 2);
          seen.add(bigram);
          const bgSyns: string[] | undefined = SYNONYM_MAP[bigram];
          if (bgSyns !== undefined) {
            for (let s: number = 0; s < bgSyns.length; s++) {
              seen.add(bgSyns[s]);
            }
          }
        }
      }
    }
    return Array.from(seen);
  }
}
