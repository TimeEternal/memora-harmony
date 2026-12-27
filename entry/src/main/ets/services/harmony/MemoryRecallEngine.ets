import { MemoryCard } from '../../model/MemoraModels';

export interface ScoredRecallCandidate {
  card: MemoryCard;
  score: number;
  matchPercent: number;
}

export interface SmartSearchAnswer {
  headline: string;
  detail: string;
  matchedCards: MemoryCard[];
  candidates: ScoredRecallCandidate[];
  isHighConfidence: boolean;
}

interface ScoredCard {
  card: MemoryCard;
  score: number;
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

const BARE_RECALL_TERMS: string[] = ['取件码', '快递码', '停车位', '车位'];

const DEADLINE_KEYWORDS: string[] = ['到期', '快过', '截止', '预约', '待办', '提醒', '复查'];

const PARKING_KEYWORDS: string[] = ['车停', '车位', '停车', '找车'];

const STOP_WORDS: string[] = [
  '上个月', '去年', '之前', '最近', '朋友', '推荐', '那家', '什么', '叫什么', '有哪些',
  '多少钱', '多少', '在哪', '哪里', '时候', '事情', '我的', '我', '的', '了', '吗', '呢', '？', '?', '，', '。',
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

/**
 * Natural-language voice intent classifier (SAVE vs ASK) and semantic recall ranker.
 */
export class MemoryRecallEngine {
  private static containsAny(text: string, keywords: string[]): boolean {
    for (let i: number = 0; i < keywords.length; i++) {
      if (text.includes(keywords[i])) {
        return true;
      }
    }
    return false;
  }

  private static buildSequentialCandidates(
    cards: MemoryCard[],
    baseScore: number,
    scoreStep: number,
    basePct: number,
    pctStep: number,
    minPct: number
  ): ScoredRecallCandidate[] {
    const result: ScoredRecallCandidate[] = [];
    for (let i: number = 0; i < cards.length; i++) {
      const item: ScoredRecallCandidate = {
        card: cards[i],
        score: baseScore - i * scoreStep,
        matchPercent: Math.max(minPct, basePct - i * pctStep),
      };
      result.push(item);
    }
    return result;
  }

  /**
   * High-precision classifier distinguishing SAVE ("存记忆") vs ASK ("取/问记忆").
   *
   * Priority order:
   * 1. Explicit SAVE imperatives ("帮我记", "记住", "存一下", "提醒我", "别忘了") -> 'save'
   * 2. Explicit ASK imperatives ("帮我找", "查一下", "搜一下", "看看我存的") -> 'ask'
   * 3. Explicit question structures -> 'ask'
   * 4. Past-recall phrases without concrete new facts -> 'ask'
   * 5. Bare recall terms -> 'ask'
   * 6. Default -> 'save'
   */
  static classifyVoiceIntent(sentence: string): 'ask' | 'save' {
    const q: string = sentence.trim().toLowerCase();
    if (q.length === 0) {
      return 'save';
    }

    if (MemoryRecallEngine.containsAny(q, EXPLICIT_SAVE_VERBS)) {
      return 'save';
    }
    if (MemoryRecallEngine.containsAny(q, EXPLICIT_ASK_VERBS)) {
      return 'ask';
    }
    if (MemoryRecallEngine.containsAny(q, EXPLICIT_QUESTIONS)) {
      return 'ask';
    }

    const hasPastAnchor: boolean = MemoryRecallEngine.containsAny(q, PAST_ANCHORS);
    const hasNewFactSignal: boolean =
      PICKUP_CODE_REGEX.test(q) ||
      PARKING_SLOT_REGEX.test(q) ||
      MemoryRecallEngine.containsAny(q, NEW_FACT_KEYWORDS);

    if (hasPastAnchor && !hasNewFactSignal) {
      return 'ask';
    }
    if (BARE_RECALL_TERMS.includes(q) && !hasNewFactSignal) {
      return 'ask';
    }

    return 'save';
  }

  /**
   * Natural-language smart recall search across active memories with intent shortcuts,
   * Chinese bigram expansion, and domain synonyms.
   */
  static smartSearchMemories(query: string, allMemories: MemoryCard[]): SmartSearchAnswer | null {
    const q: string = query.trim();
    if (q.length === 0) {
      return null;
    }

    const active: MemoryCard[] = allMemories.filter((m: MemoryCard) => m.lifecycle !== 'deleted');
    const qLower: string = q.toLowerCase();

    // Intent A: Expiring / Deadline / Follow-up questions
    if (MemoryRecallEngine.containsAny(qLower, DEADLINE_KEYWORDS)) {
      const dueCards: MemoryCard[] = active.filter(
        (m: MemoryCard) =>
          (m.urgencyBadge !== undefined && m.urgencyBadge.length > 0) ||
          m.category === 'coupon' ||
          m.category === 'notice' ||
          m.category === 'medical' ||
          m.category === 'ticket'
      );
      if (dueCards.length > 0) {
        const titles: string = dueCards
          .slice(0, 2)
          .map((c: MemoryCard) => `《${c.title}》(${c.urgencyBadge ?? '待处理'})`)
          .join('、');
        return {
          headline: `为你找到 ${dueCards.length} 条临近待处理记忆`,
          detail: `最紧迫的是 ${titles}，建议优先处理。`,
          matchedCards: dueCards,
          candidates: MemoryRecallEngine.buildSequentialCandidates(dueCards, 12, 2, 96, 9, 68),
          isHighConfidence: dueCards.length === 1,
        };
      }
    }

    // Intent B: Parking spot recall
    if (MemoryRecallEngine.containsAny(qLower, PARKING_KEYWORDS)) {
      const parkCards: MemoryCard[] = active.filter(
        (m: MemoryCard) =>
          m.category === 'parking' || m.title.includes('车位') || m.userNote.includes('停车')
      );
      if (parkCards.length > 0) {
        const latest: MemoryCard = parkCards[0];
        return {
          headline: `最近停车记录：${latest.title}`,
          detail: latest.location !== undefined
            ? `位于 ${latest.location.locationName} · ${latest.userNote}`
            : latest.userNote,
          matchedCards: parkCards,
          candidates: MemoryRecallEngine.buildSequentialCandidates(parkCards, 15, 3, 98, 10, 72),
          isHighConfidence: true,
        };
      }
    }

    // Intent C: Conversational keyword + bigram + synonym scoring across all memories
    const finalTerms: string[] = MemoryRecallEngine.expandQueryTerms(qLower);
    const scored: ScoredCard[] = [];
    for (let i: number = 0; i < active.length; i++) {
      const m: MemoryCard = active[i];
      const tags: string = m.aiFields?.implicitTags ? m.aiFields.implicitTags.join(' ') : '';
      const haystack: string =
        `${m.title} ${m.userNote} ${m.ocrText} ${m.spaceName} ${tags} ${m.capturedAt ?? ''} ${m.capturedTimeLabel ?? ''} ${m.updatedAtLabel} ${m.location?.locationName ?? ''} ${m.location?.businessDistrict ?? ''} ${m.location?.fullAddress ?? ''} ${m.aiFields?.amountPaid ?? ''} ${m.aiFields?.pickupOrVoucherCode ?? ''}`.toLowerCase();

      let score: number = 0;
      if (haystack.includes(qLower)) {
        score += 10;
      }
      for (let t: number = 0; t < finalTerms.length; t++) {
        if (finalTerms[t].length >= 1 && haystack.includes(finalTerms[t])) {
          score += finalTerms[t].length >= 2 ? 3 : 1;
        }
      }
      if (score > 0) {
        scored.push({ card: m, score });
      }
    }

    scored.sort((a: ScoredCard, b: ScoredCard) => b.score - a.score);
    const matched: MemoryCard[] = scored.map((s: ScoredCard) => s.card);

    if (matched.length === 0) {
      return null;
    }

    const maxScore: number = scored[0].score;
    const secondScore: number = scored.length > 1 ? scored[1].score : 0;
    const candidates: ScoredRecallCandidate[] = scored.map((s: ScoredCard) => {
      const pct: number = Math.min(99, Math.max(55, Math.round((s.score / Math.max(maxScore, 1)) * 96)));
      const item: ScoredRecallCandidate = {
        card: s.card,
        score: s.score,
        matchPercent: pct,
      };
      return item;
    });
    const isHighConf: boolean = scored.length === 1 || (maxScore >= 6 && maxScore >= secondScore + 3);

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
    const expanded: string[] = [];
    for (let i: number = 0; i < baseTokens.length; i++) {
      const tok: string = baseTokens[i];
      expanded.push(tok);
      // Also split 2-char Chinese bigrams for flexible matching (e.g. "杭州烧烤店" -> "杭州", "烧烤")
      if (tok.length >= 3) {
        for (let j: number = 0; j < tok.length - 1; j++) {
          expanded.push(tok.slice(j, j + 2));
        }
      }
    }

    const finalTerms: string[] = [];
    for (let i: number = 0; i < expanded.length; i++) {
      const term: string = expanded[i];
      if (!finalTerms.includes(term)) {
        finalTerms.push(term);
      }
      const syns: string[] | undefined = SYNONYM_MAP[term];
      if (syns !== undefined) {
        for (let s: number = 0; s < syns.length; s++) {
          if (!finalTerms.includes(syns[s])) {
            finalTerms.push(syns[s]);
          }
        }
      }
    }
    return finalTerms;
  }
}
