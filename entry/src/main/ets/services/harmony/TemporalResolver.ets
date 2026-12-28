import { MemoryCard } from '../../model/MemoraModels';

export interface ResolvedTemporalEvent {
  eventAt?: string;
  remindAt?: string;
  expireArchiveAt?: string;
  rawPhrase?: string;
  hasExplicitTime: boolean;
  isRelativeResolved: boolean;
}

interface TimeOfDayInfo {
  hour: number;
  minute: number;
  explicit: boolean;
}

const WEEKDAY_LABELS: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

/**
 * Resolves Chinese relative and explicit date/time phrases into concrete absolute
 * ISO-8601 local timestamps (`+08:00` or device local offset) so memories never
 * stay frozen as "下周一" or "明天" forever and auto-archive after expiry.
 */
export class TemporalResolver {
  private static pad2(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }

  private static formatIsoWithLocalOffset(d: Date): string {
    const year: number = d.getFullYear();
    const month: string = TemporalResolver.pad2(d.getMonth() + 1);
    const day: string = TemporalResolver.pad2(d.getDate());
    const hh: string = TemporalResolver.pad2(d.getHours());
    const mm: string = TemporalResolver.pad2(d.getMinutes());
    const ss: string = TemporalResolver.pad2(d.getSeconds());
    const offsetMin: number = -d.getTimezoneOffset();
    const sign: string = offsetMin >= 0 ? '+' : '-';
    const absMin: number = Math.abs(offsetMin);
    const offH: string = TemporalResolver.pad2(Math.floor(absMin / 60));
    const offM: string = TemporalResolver.pad2(absMin % 60);
    return `${year}-${month}-${day}T${hh}:${mm}:${ss}${sign}${offH}:${offM}`;
  }

  private static parseChineseNumber(raw: string): number {
    const trimmed: string = raw.trim();
    if (/^\d+$/.test(trimmed)) {
      return parseInt(trimmed, 10);
    }
    const digitMap: Map<string, number> = new Map<string, number>([
      ['零', 0], ['一', 1], ['二', 2], ['两', 2], ['三', 3], ['四', 4],
      ['五', 5], ['六', 6], ['七', 7], ['八', 8], ['九', 9], ['十', 10],
    ]);
    if (trimmed.length === 1) {
      return digitMap.get(trimmed) ?? 0;
    }
    if (trimmed.startsWith('十') && trimmed.length === 2) {
      return 10 + (digitMap.get(trimmed.charAt(1)) ?? 0);
    }
    if (trimmed.endsWith('十') && trimmed.length === 2) {
      return (digitMap.get(trimmed.charAt(0)) ?? 0) * 10;
    }
    if (trimmed.length === 3 && trimmed.charAt(1) === '十') {
      return (digitMap.get(trimmed.charAt(0)) ?? 0) * 10 + (digitMap.get(trimmed.charAt(2)) ?? 0);
    }
    return 0;
  }

  private static weekdayCharToIndex(ch: string): number {
    if (ch === '一') { return 1; }
    if (ch === '二') { return 2; }
    if (ch === '三') { return 3; }
    if (ch === '四') { return 4; }
    if (ch === '五') { return 5; }
    if (ch === '六') { return 6; }
    if (ch === '日' || ch === '天') { return 0; }
    return -1;
  }

  private static startOfDay(ms: number): Date {
    const d: Date = new Date(ms);
    return new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, 0, 0, 0);
  }

  private static addDays(base: Date, days: number): Date {
    return new Date(
      base.getFullYear(),
      base.getMonth(),
      base.getDate() + days,
      base.getHours(),
      base.getMinutes(),
      base.getSeconds(),
      0
    );
  }

  private static extractTimeOfDay(text: string): TimeOfDayInfo | null {
    // 1. Explicit HH:mm (e.g., 10:00, 19:30)
    const hhmm: RegExpMatchArray | null = text.match(/(\d{1,2})\s*[:：]\s*(\d{2})/);
    if (hhmm !== null) {
      const h: number = parseInt(hhmm[1], 10);
      const m: number = parseInt(hhmm[2], 10);
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        return { hour: h, minute: m, explicit: true };
      }
    }

    // 2. Chinese spoken time: 上午/下午/晚上/傍晚/中午/明晚/今晚 + X点(半|Y分)
    const cnTime: RegExpMatchArray | null = text.match(
      /(上午|早上|今早|明早|中午|下午|傍晚|晚上|今晚|明晚)?\s*([0-9一二两三四五六七八九十]{1,3})\s*点\s*(半|(\d{1,2})\s*分?)?/
    );
    if (cnTime !== null) {
      const period: string = cnTime[1] ?? '';
      let h: number = TemporalResolver.parseChineseNumber(cnTime[2]);
      let m: number = 0;
      if (cnTime[3] === '半') {
        m = 30;
      } else if (cnTime[4] !== undefined && cnTime[4].length > 0) {
        m = parseInt(cnTime[4], 10);
      }
      if (period === '下午' || period === '傍晚' || period === '晚上' || period === '今晚' || period === '明晚') {
        if (h >= 1 && h < 12) {
          h += 12;
        }
      } else if (period === '中午' && h >= 1 && h <= 2) {
        h += 12;
      }
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        return { hour: h, minute: m, explicit: true };
      }
    }

    // 3. Period keywords without exact hour
    if (text.includes('今晚') || text.includes('明晚') || text.includes('晚上') || text.includes('傍晚')) {
      return { hour: 19, minute: 0, explicit: false };
    }
    if (text.includes('今早') || text.includes('明早') || text.includes('早上') || text.includes('上午')) {
      return { hour: 9, minute: 0, explicit: false };
    }
    if (text.includes('中午')) {
      return { hour: 12, minute: 0, explicit: false };
    }
    if (text.includes('下午')) {
      return { hour: 14, minute: 0, explicit: false };
    }
    return null;
  }

  private static computeAdvanceRemindAt(
    eventDate: Date,
    advanceDays: number,
    explicitTime: TimeOfDayInfo | null
  ): Date {
    const remindDate: Date = TemporalResolver.addDays(eventDate, -advanceDays);
    if (explicitTime !== null && explicitTime.explicit) {
      remindDate.setHours(explicitTime.hour, explicitTime.minute, 0, 0);
    } else if (eventDate.getHours() >= 18) {
      remindDate.setHours(19, 0, 0, 0);
    } else {
      remindDate.setHours(9, 0, 0, 0);
    }
    return remindDate;
  }

  private static computeExpireArchiveDate(eventDate: Date, hasExplicitTime: boolean): Date {
    const endOfDay: Date = new Date(
      eventDate.getFullYear(),
      eventDate.getMonth(),
      eventDate.getDate(),
      23,
      59,
      59,
      0
    );
    if (!hasExplicitTime) {
      return endOfDay;
    }
    const plus12h: Date = new Date(eventDate.getTime() + 12 * 60 * 60 * 1000);
    return plus12h.getTime() > endOfDay.getTime() ? plus12h : endOfDay;
  }

  /**
   * Parse relative/explicit Chinese time expressions into concrete timestamps.
   * Passing `anchorEventIso` lets phrases like "提前 1 天 19:00" anchor to the stored event date.
   */
  static resolveFromText(
    text: string,
    referenceMs: number = Date.now(),
    anchorEventIso?: string
  ): ResolvedTemporalEvent {
    const trimmed: string = text.trim();
    if (trimmed.length === 0) {
      return { hasExplicitTime: false, isRelativeResolved: false };
    }

    const baseDay: Date = TemporalResolver.startOfDay(referenceMs);
    const refDate: Date = new Date(referenceMs);
    const refYear: number = baseDay.getFullYear();
    // Monday-first weekday index: Mon=0 .. Sun=6
    const refMondayIdx: number = (baseDay.getDay() + 6) % 7;

    const timeInfo: TimeOfDayInfo | null =
      TemporalResolver.extractTimeOfDay(trimmed);

    // 0. Check advance reminder rule ("提前N天") anchored to anchorEventIso
    const advanceMatch: RegExpMatchArray | null = trimmed.match(/提前\s*([0-9一二两三四五六七八九十]{1,3})\s*天/);
    if (advanceMatch !== null && anchorEventIso !== undefined && anchorEventIso.length > 0) {
      const anchorMs: number = Date.parse(anchorEventIso);
      if (!isNaN(anchorMs)) {
        const advDays: number = Math.max(1, TemporalResolver.parseChineseNumber(advanceMatch[1]));
        const anchorDate: Date = new Date(anchorMs);
        const remindDate: Date = TemporalResolver.computeAdvanceRemindAt(anchorDate, advDays, timeInfo);
        const expireDate: Date = TemporalResolver.computeExpireArchiveDate(anchorDate, true);
        return {
          eventAt: TemporalResolver.formatIsoWithLocalOffset(anchorDate),
          remindAt: TemporalResolver.formatIsoWithLocalOffset(remindDate),
          expireArchiveAt: TemporalResolver.formatIsoWithLocalOffset(expireDate),
          rawPhrase: advanceMatch[0],
          hasExplicitTime: timeInfo?.explicit ?? false,
          isRelativeResolved: true,
        };
      }
    }

    // 1. Half hour / N hours later
    if (trimmed.includes('半小时后')) {
      const target: Date = new Date(referenceMs + 30 * 60 * 1000);
      target.setSeconds(0, 0);
      return {
        eventAt: TemporalResolver.formatIsoWithLocalOffset(target),
        remindAt: TemporalResolver.formatIsoWithLocalOffset(target),
        expireArchiveAt: TemporalResolver.formatIsoWithLocalOffset(
          TemporalResolver.computeExpireArchiveDate(target, true)
        ),
        rawPhrase: '半小时后',
        hasExplicitTime: true,
        isRelativeResolved: true,
      };
    }
    const hoursMatch: RegExpMatchArray | null = trimmed.match(/([0-9一二两三四五六七八九十]{1,3})\s*个?小时后/);
    if (hoursMatch !== null) {
      const hours: number = TemporalResolver.parseChineseNumber(hoursMatch[1]);
      if (hours > 0 && hours <= 240) {
        const target: Date = new Date(referenceMs + hours * 60 * 60 * 1000);
        target.setSeconds(0, 0);
        return {
          eventAt: TemporalResolver.formatIsoWithLocalOffset(target),
          remindAt: TemporalResolver.formatIsoWithLocalOffset(target),
          expireArchiveAt: TemporalResolver.formatIsoWithLocalOffset(
            TemporalResolver.computeExpireArchiveDate(target, true)
          ),
          rawPhrase: hoursMatch[0],
          hasExplicitTime: true,
          isRelativeResolved: true,
        };
      }
    }

    let targetDay: Date | null = null;
    let rawPhrase: string | undefined = undefined;
    let isRelative: boolean = false;
    let defaultHour: number = 9;
    let defaultMinute: number = 0;
    let treatAsDeadlineEndOfDay: boolean = false;

    // 2. Explicit YYYY-MM-DD / YYYY/MM/DD / YYYY年M月D日
    const fullDateMatch: RegExpMatchArray | null = trimmed.match(
      /(\d{4})\s*[-/年]\s*(\d{1,2})\s*[-/月]\s*(\d{1,2})\s*日?/
    );
    if (fullDateMatch !== null) {
      const y: number = parseInt(fullDateMatch[1], 10);
      const m: number = parseInt(fullDateMatch[2], 10);
      const d: number = parseInt(fullDateMatch[3], 10);
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        targetDay = new Date(y, m - 1, d, 0, 0, 0, 0);
        rawPhrase = fullDateMatch[0];
        isRelative = false;
      }
    }

    // 3. Relative N months later (e.g., 三个月后复查)
    if (targetDay === null) {
      const monthsMatch: RegExpMatchArray | null = trimmed.match(/([0-9一二两三四五六七八九十]{1,3})\s*个?月后/);
      if (monthsMatch !== null) {
        const months: number = TemporalResolver.parseChineseNumber(monthsMatch[1]);
        if (months > 0 && months <= 60) {
          targetDay = new Date(baseDay.getFullYear(), baseDay.getMonth() + months, baseDay.getDate(), 0, 0, 0, 0);
          rawPhrase = monthsMatch[0];
          isRelative = true;
          defaultHour = 9;
        }
      }
    }

    // 4. 下周[一二三四五六日天] / 下周末 / bare 下周 (strict Monday-first week math)
    if (targetDay === null) {
      const nextWeekDayMatch: RegExpMatchArray | null = trimmed.match(/下个?周([一二三四五六日天])/);
      if (nextWeekDayMatch !== null) {
        const jsDay: number = TemporalResolver.weekdayCharToIndex(nextWeekDayMatch[1]);
        const targetMonIdx: number = (jsDay + 6) % 7;
        const deltaDays: number = (7 - refMondayIdx) + targetMonIdx;
        targetDay = TemporalResolver.addDays(baseDay, deltaDays);
        rawPhrase = nextWeekDayMatch[0];
        isRelative = true;
        defaultHour = 10;
      } else if (trimmed.includes('下周末')) {
        const deltaDays: number = (7 - refMondayIdx) + 5; // Next Saturday
        targetDay = TemporalResolver.addDays(baseDay, deltaDays);
        rawPhrase = '下周末';
        isRelative = true;
        defaultHour = 10;
      } else if (/下个?周/.test(trimmed)) {
        const deltaDays: number = 7 - refMondayIdx; // Next Monday
        targetDay = TemporalResolver.addDays(baseDay, deltaDays);
        rawPhrase = '下周';
        isRelative = true;
        defaultHour = 9;
      }
    }

    // 5. 本周[一二三四五六日天] / 这周[一..日] / 本周末
    if (targetDay === null) {
      const thisWeekDayMatch: RegExpMatchArray | null = trimmed.match(/(?:本周|这周)([一二三四五六日天])/);
      if (thisWeekDayMatch !== null) {
        const jsDay: number = TemporalResolver.weekdayCharToIndex(thisWeekDayMatch[1]);
        const targetMonIdx: number = (jsDay + 6) % 7;
        let deltaDays: number = targetMonIdx - refMondayIdx;
        if (deltaDays < 0) {
          deltaDays += 7;
        }
        targetDay = TemporalResolver.addDays(baseDay, deltaDays);
        rawPhrase = thisWeekDayMatch[0];
        isRelative = true;
        defaultHour = 10;
      } else if (trimmed.includes('本周末') || trimmed.includes('这周末')) {
        let deltaDays: number = 5 - refMondayIdx; // Saturday
        if (deltaDays < 0) {
          deltaDays = 0; // If already Sunday, anchor today
        }
        targetDay = TemporalResolver.addDays(baseDay, deltaDays);
        rawPhrase = trimmed.includes('本周末') ? '本周末' : '这周末';
        isRelative = true;
        defaultHour = 10;
      }
    }

    // 6. 下个月X号/日 / 下月X号/日
    if (targetDay === null) {
      const nextMonthMatch: RegExpMatchArray | null = trimmed.match(/下个?月\s*(\d{1,2})\s*[号日]/);
      if (nextMonthMatch !== null) {
        const d: number = parseInt(nextMonthMatch[1], 10);
        if (d >= 1 && d <= 31) {
          targetDay = new Date(refYear, baseDay.getMonth() + 1, d, 0, 0, 0, 0);
          rawPhrase = nextMonthMatch[0];
          isRelative = true;
        }
      }
    }

    // 7. 大后天 / 后天 / 明天 / 明早 / 明晚 / 今天 / 今早 / 今晚
    if (targetDay === null) {
      if (trimmed.includes('大后天')) {
        targetDay = TemporalResolver.addDays(baseDay, 3);
        rawPhrase = '大后天';
        isRelative = true;
      } else if (trimmed.includes('后天')) {
        targetDay = TemporalResolver.addDays(baseDay, 2);
        rawPhrase = '后天';
        isRelative = true;
      } else if (trimmed.includes('明天') || trimmed.includes('明早') || trimmed.includes('明晚')) {
        targetDay = TemporalResolver.addDays(baseDay, 1);
        rawPhrase = trimmed.includes('明晚') ? '明晚' : (trimmed.includes('明早') ? '明早' : '明天');
        isRelative = true;
        if (trimmed.includes('明晚')) { defaultHour = 19; }
      } else if (trimmed.includes('今天') || trimmed.includes('今早') || trimmed.includes('今晚')) {
        targetDay = new Date(baseDay.getTime());
        rawPhrase = trimmed.includes('今晚') ? '今晚' : (trimmed.includes('今早') ? '今早' : '今天');
        isRelative = true;
        if (trimmed.includes('今晚')) { defaultHour = 19; }
      }
    }

    // 8. N天后 / N天内 / 剩N天
    if (targetDay === null) {
      const daysMatch: RegExpMatchArray | null = trimmed.match(
        /(?:剩|还有)?\s*([0-9一二两三四五六七八九十]{1,3})\s*天(?:后|内|预约|过期|到期)?/
      );
      if (
        daysMatch !== null &&
        (trimmed.includes('天后') || trimmed.includes('天内') || trimmed.includes('剩') || trimmed.includes('还有'))
      ) {
        const nDays: number = TemporalResolver.parseChineseNumber(daysMatch[1]);
        if (nDays >= 0 && nDays <= 3650) {
          targetDay = TemporalResolver.addDays(baseDay, nDays);
          rawPhrase = daysMatch[0].trim();
          isRelative = true;
          treatAsDeadlineEndOfDay = !timeInfo?.explicit && (trimmed.includes('剩') || trimmed.includes('内'));
          if (treatAsDeadlineEndOfDay) {
            defaultHour = 23;
            defaultMinute = 59;
          }
        }
      }
    }

    // 9. Bare 周[一..日] / 星期[一..日] -> next upcoming >= today
    if (targetDay === null) {
      const bareWeekday: RegExpMatchArray | null = trimmed.match(/(?:星期|周)([一二三四五六日天])/);
      if (bareWeekday !== null) {
        const jsDay: number = TemporalResolver.weekdayCharToIndex(bareWeekday[1]);
        let deltaDays: number = (jsDay - baseDay.getDay() + 7) % 7;
        if (deltaDays === 0 && timeInfo !== null) {
          const checkDate: Date = new Date(refYear, baseDay.getMonth(), baseDay.getDate(), timeInfo.hour, timeInfo.minute, 0, 0);
          if (checkDate.getTime() < refDate.getTime()) {
            deltaDays = 7;
          }
        }
        targetDay = TemporalResolver.addDays(baseDay, deltaDays);
        rawPhrase = bareWeekday[0];
        isRelative = true;
      }
    }

    // 10. Explicit M月D日/号 or MM-DD (rolls to next year if already passed by > 1 day)
    if (targetDay === null) {
      const mdMatch: RegExpMatchArray | null = trimmed.match(/(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?/);
      const dashMdMatch: RegExpMatchArray | null = mdMatch === null ? trimmed.match(/\b(\d{1,2})-(\d{1,2})\b/) : null;
      const chosen: RegExpMatchArray | null = mdMatch ?? dashMdMatch;
      if (chosen !== null) {
        const m: number = parseInt(chosen[1], 10);
        const d: number = parseInt(chosen[2], 10);
        if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          let cand: Date = new Date(refYear, m - 1, d, 0, 0, 0, 0);
          if (cand.getTime() < baseDay.getTime() - 24 * 60 * 60 * 1000) {
            cand = new Date(refYear + 1, m - 1, d, 0, 0, 0, 0);
          }
          targetDay = cand;
          rawPhrase = chosen[0];
          isRelative = false;
          if (trimmed.includes('前有效') || trimmed.includes('截止') || trimmed.includes('过期') || dashMdMatch !== null) {
            treatAsDeadlineEndOfDay = true;
            defaultHour = 23;
            defaultMinute = 59;
          }
        }
      }
    }

    if (targetDay === null) {
      return { hasExplicitTime: false, isRelativeResolved: false };
    }

    const hour: number = timeInfo !== null ? timeInfo.hour : defaultHour;
    const minute: number = timeInfo !== null ? timeInfo.minute : defaultMinute;
    const eventDate: Date = new Date(
      targetDay.getFullYear(),
      targetDay.getMonth(),
      targetDay.getDate(),
      hour,
      minute,
      treatAsDeadlineEndOfDay && (timeInfo === null || !timeInfo.explicit) ? 59 : 0,
      0
    );

    const hasExplicitTime: boolean = timeInfo !== null && timeInfo.explicit;
    let remindDate: Date = eventDate;
    if (advanceMatch !== null) {
      const advDays: number = Math.max(1, TemporalResolver.parseChineseNumber(advanceMatch[1]));
      remindDate = TemporalResolver.computeAdvanceRemindAt(eventDate, advDays, null);
    } else if (eventDate.getHours() >= 10 && hasExplicitTime) {
      // Friendly default: 1 hour before explicit daytime appointments
      remindDate = new Date(eventDate.getTime() - 60 * 60 * 1000);
    }

    const expireDate: Date = TemporalResolver.computeExpireArchiveDate(eventDate, hasExplicitTime);
    return {
      eventAt: TemporalResolver.formatIsoWithLocalOffset(eventDate),
      remindAt: TemporalResolver.formatIsoWithLocalOffset(remindDate),
      expireArchiveAt: TemporalResolver.formatIsoWithLocalOffset(expireDate),
      rawPhrase,
      hasExplicitTime,
      isRelativeResolved: isRelative,
    };
  }

  static formatFullEventDate(iso: string): string {
    const ms: number = Date.parse(iso);
    if (isNaN(ms)) {
      return iso;
    }
    const d: Date = new Date(ms);
    const hh: string = TemporalResolver.pad2(d.getHours());
    const mm: string = TemporalResolver.pad2(d.getMinutes());
    const datePart: string = `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
    if (d.getHours() === 23 && d.getMinutes() === 59) {
      return datePart;
    }
    return `${datePart} ${hh}:${mm}`;
  }

  static formatShortEventDate(iso: string, nowMs: number = Date.now()): string {
    const ms: number = Date.parse(iso);
    if (isNaN(ms)) {
      return iso;
    }
    const d: Date = new Date(ms);
    const hh: string = TemporalResolver.pad2(d.getHours());
    const mm: string = TemporalResolver.pad2(d.getMinutes());
    const dayDiff: number = Math.abs(
      Math.round((ms - nowMs) / (24 * 60 * 60 * 1000))
    );
    const showYear: boolean = dayDiff > 90;
    const datePart: string = showYear
      ? `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`
      : `${d.getMonth() + 1}月${d.getDate()}日`;
    if (d.getHours() === 23 && d.getMinutes() === 59) {
      return datePart;
    }
    return `${datePart} ${hh}:${mm}`;
  }

  static formatCompactDateOnly(iso: string, nowMs: number = Date.now()): string {
    const ms: number = Date.parse(iso);
    if (isNaN(ms)) {
      return '';
    }
    const d: Date = new Date(ms);
    const dayDiff: number = Math.abs(
      Math.round((ms - nowMs) / (24 * 60 * 60 * 1000))
    );
    if (dayDiff > 90) {
      return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
    }
    return `${d.getMonth() + 1}月${d.getDate()}日`;
  }

  static isExpired(card: MemoryCard, nowMs: number = Date.now()): boolean {
    const expIso: string | undefined = card.expireArchiveAt ?? card.aiFields?.expireArchiveAt;
    if (expIso === undefined || expIso.length === 0) {
      return false;
    }
    const expMs: number = Date.parse(expIso);
    if (isNaN(expMs)) {
      return false;
    }
    return expMs < nowMs;
  }

  /**
   * Compute a live countdown / concrete calendar badge from stored absolute timestamps.
   * Never leaves stale frozen labels like "下周一 09:00".
   */
  static formatDynamicUrgencyBadge(card: MemoryCard, nowMs: number = Date.now()): string | undefined {
    const targetIso: string | undefined =
      card.eventAt ?? card.remindAt ?? card.aiFields?.eventAt ?? card.aiFields?.remindAt;
    if (targetIso === undefined || targetIso.length === 0) {
      return card.urgencyBadge;
    }
    const targetMs: number = Date.parse(targetIso);
    if (isNaN(targetMs)) {
      return card.urgencyBadge;
    }
    const expireIso: string | undefined = card.expireArchiveAt ?? card.aiFields?.expireArchiveAt;
    if (expireIso !== undefined && expireIso.length > 0) {
      const expMs: number = Date.parse(expireIso);
      if (!isNaN(expMs) && expMs < nowMs) {
        return undefined;
      }
    }
    if (targetMs < nowMs) {
      return '已到期';
    }

    const d: Date = new Date(targetMs);
    const todayStart: Date = TemporalResolver.startOfDay(nowMs);
    const targetStart: Date = TemporalResolver.startOfDay(targetMs);
    const dayDiff: number = Math.round((targetStart.getTime() - todayStart.getTime()) / (24 * 60 * 60 * 1000));
    const hh: string = TemporalResolver.pad2(d.getHours());
    const mm: string = TemporalResolver.pad2(d.getMinutes());
    const isAllDayDeadline: boolean = d.getHours() === 23 && d.getMinutes() === 59;

    if (dayDiff === 0) {
      const diffHours: number = Math.ceil((targetMs - nowMs) / (60 * 60 * 1000));
      if (!isAllDayDeadline && diffHours <= 6) {
        return diffHours <= 1 ? '1小时内' : `剩${diffHours}小时`;
      }
      return isAllDayDeadline ? '今天截止' : `今天 ${hh}:${mm}`;
    }
    if (dayDiff === 1) {
      return isAllDayDeadline ? '明天截止' : `明天 ${hh}:${mm}`;
    }
    if (dayDiff === 2) {
      return isAllDayDeadline ? '后天截止' : `后天 ${hh}:${mm}`;
    }
    if (dayDiff >= 3 && dayDiff <= 6) {
      if (isAllDayDeadline) {
        return `剩${dayDiff}天`;
      }
      return `${d.getMonth() + 1}/${d.getDate()} ${WEEKDAY_LABELS[d.getDay()]} ${hh}:${mm}`;
    }
    if (dayDiff > 90) {
      return `${d.getFullYear()}-${TemporalResolver.pad2(d.getMonth() + 1)}-${TemporalResolver.pad2(d.getDate())}`;
    }
    return isAllDayDeadline
      ? `${d.getMonth() + 1}月${d.getDate()}日截止`
      : `${d.getMonth() + 1}月${d.getDate()}日 ${hh}:${mm}`;
  }

  /**
   * Replace frozen relative phrases ("下周一", "明天", "后天", "下周") in titles/headlines
   * with the resolved concrete calendar date (e.g. "1月4日").
   */
  static replaceRelativePhraseWithConcreteDate(
    text: string,
    resolved: ResolvedTemporalEvent,
    nowMs: number = Date.now()
  ): string {
    if (!resolved.isRelativeResolved || resolved.eventAt === undefined || resolved.rawPhrase === undefined) {
      return text;
    }
    const concreteDate: string = TemporalResolver.formatCompactDateOnly(resolved.eventAt, nowMs);
    if (concreteDate.length === 0) {
      return text;
    }
    // Strip trailing time-of-day only for replacement if phrase contains just date words
    const datePhrase: string = resolved.rawPhrase;
    if (text.includes(datePhrase)) {
      return text.replace(datePhrase, concreteDate);
    }
    const fallbackWords: string[] = ['下周一', '下周二', '下周三', '下周四', '下周五', '下周六', '下周日', '下周天', '下周末', '大后天', '后天', '明天', '明晚', '明早', '下周'];
    for (let i: number = 0; i < fallbackWords.length; i++) {
      if (text.includes(fallbackWords[i])) {
        return text.replace(fallbackWords[i], concreteDate);
      }
    }
    return text;
  }
}
