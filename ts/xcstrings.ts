// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// Framework-agnostic 6-slot CLDR plural and Xcode printf runtime for TypeScript consumers.
export type PluralSlotTuple = readonly [string, string, string, string, string, string];

const PLACEHOLDER_RE = /%(?:%|(?:([0-9]+)\$)?(@|lld))/g;

export function cldrSlotIndex(langTag: string, count: number): 0 | 1 | 2 | 3 | 4 | 5 {
  const base = langTag.replace('_', '-').split('-', 1)[0]?.toLowerCase() ?? '';
  const n = Math.abs(Math.trunc(count));
  const m10 = n % 10;
  const m100 = n % 100;

  if (base === 'ru' || base === 'uk' || base === 'be') {
    if (m10 === 1 && m100 !== 11) return 1;
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return 3;
    return 4;
  }
  if (base === 'pl') {
    if (n === 1) return 1;
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return 3;
    return 4;
  }
  if (base === 'cs' || base === 'sk') {
    if (n === 1) return 1;
    if (n >= 2 && n <= 4) return 3;
    return 5;
  }
  if (base === 'ar') {
    if (n === 0) return 0;
    if (n === 1) return 1;
    if (n === 2) return 2;
    if (m100 >= 3 && m100 <= 10) return 3;
    if (m100 >= 11) return 4;
    return 5;
  }
  if (base === 'ja' || base === 'zh' || base === 'ko' || base === 'vi' || base === 'th') {
    return 5;
  }
  if (base === 'fr' || base === 'pt') {
    return n <= 1 ? 1 : 5;
  }
  return n === 1 ? 1 : 5;
}

export function selectPluralSlot(langTag: string, count: number, slots: PluralSlotTuple): string {
  const n = Math.trunc(count);
  if (n === 0 && slots[0].length > 0) return slots[0];
  const idx = cldrSlotIndex(langTag, n);
  return slots[idx] || slots[5];
}

export function formatXcTemplate(template: string, args: readonly (string | number)[]): string {
  let seqIdx = 0;
  return template.replace(PLACEHOLDER_RE, (full, posStr: string | undefined, kind: string | undefined) => {
    if (!kind) return '%';
    const idx = posStr ? Number.parseInt(posStr, 10) - 1 : seqIdx++;
    if (idx < 0 || idx >= args.length) return full;
    const val = args[idx];
    if (kind === 'lld') {
      const num = typeof val === 'number' ? Math.trunc(val) : Number.parseInt(String(val), 10);
      return Number.isFinite(num) ? String(num) : '0';
    }
    return String(val);
  });
}

export function detectLocaleFromTag(
  tag: string | undefined,
  supported: readonly string[],
  fallback: string,
): string {
  if (!tag) return fallback;
  const norm = tag.trim().toLowerCase().replaceAll('_', '-');
  let best = '';
  for (const code of supported) {
    const c = code.toLowerCase().replaceAll('_', '-');
    if (c.length > best.length && (norm === c || norm.startsWith(`${c}-`))) {
      best = code;
    }
  }
  return best || fallback;
}

export function resolveEffectiveLocale(
  saved: string | undefined,
  clientTag: string | undefined,
  supported: readonly string[],
  fallback: string,
): string {
  if (saved && supported.includes(saved)) return saved;
  return detectLocaleFromTag(clientTag, supported, fallback);
}
