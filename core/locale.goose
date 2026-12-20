// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// BCP-47 / POSIX language tag matching, locale resolution, and RFC 9110 Accept-Language selection.
namespace l10n;

import std;

inline fn ascii_lower_byte(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    return b;
}

inline fn norm_tag_byte(b: u8) -> u8 {
    if b == '_' { return '-'; }
    return ascii_lower_byte(b);
}

inline fn is_tag_ws(b: u8) -> bool {
    return b == ' ' || b == '\t';
}

inline fn skip_tag_ws(s: const u8[:], start: i64) -> i64 {
    var i = start;
    while i < s.len && is_tag_ws(s[i]) {
        i++;
    }
    return i;
}

// Returns true when `a` and `b` match byte-for-byte ignoring ASCII letter case.
fn ascii_eq_fold(a: const u8[:], b: const u8[:]) -> bool {
    guard a.len == b.len else { return false; }
    for i in 0..a.len {
        if ascii_lower_byte(a[i]) != ascii_lower_byte(b[i]) { return false; }
    }
    return true;
}

// Checks whether a BCP-47/POSIX language tag matches `prefix` on a subtag boundary.
// Treats ASCII letters case-insensitively and equates '-' with '_'.
//
// Example:
//   tag = "en-US",    prefix = "en"      -> returns true
//   tag = "zh_Hans",  prefix = "zh-hans" -> returns true
//   tag = "enx",      prefix = "en"      -> returns false
// Defense(subtag-boundary): Requires end-of-tag or a delimiter ('-', '_', '.', space, tab) immediately after prefix length.
// Cost: prefix collisions such as matching "enx" or "rux.UTF-8" against "en" or "ru".
fn tag_matches_prefix(tag: const u8[:], prefix: const u8[:]) -> bool {
    guard prefix.len > 0 else { return false; }
    let start = skip_tag_ws(tag, 0);
    let trimmed = tag[start..];
    guard trimmed.len >= prefix.len else { return false; }
    for i in 0..prefix.len {
        if norm_tag_byte(trimmed[i]) != norm_tag_byte(prefix[i]) { return false; }
    }
    if trimmed.len == prefix.len { return true; }
    let next = trimmed[prefix.len];
    return next == '-' || next == '_' || next == '.' || is_tag_ws(next);
}

// Looks up an exact ASCII case-insensitive match for `raw` in `codes`, returning `-1` if missing.
fn find_locale_exact(raw: const u8[:], codes: const (const u8[:])[:]) -> i64 {
    guard raw.len > 0 else { return -1; }
    for i in 0..codes.len {
        if ascii_eq_fold(raw, codes[i]) { return i; }
    }
    return -1;
}

// Detects the best matching locale index from `codes` for a client language tag (longest prefix wins).
// Returns `default_idx` when `tag` matches none of `codes`.
//
// Example:
//   tag = "zh-Hant-TW", codes = ["en", "zh", "zh-Hant"], default_idx = 0 -> returns 2
//   tag = "enx",        codes = ["ru", "en"],              default_idx = 0 -> returns 0
fn detect_locale_index(
    tag:         const u8[:],
    codes:       const (const u8[:])[:],
    default_idx: i64,
) -> i64 {
    var best_idx: i64 = -1;
    var best_len: i64 = 0;
    for i in 0..codes.len {
        if codes[i].len > best_len && tag_matches_prefix(tag, codes[i]) {
            best_idx = i;
            best_len = codes[i].len;
        }
    }
    if best_idx >= 0 { return best_idx; }
    return default_idx;
}

// Resolves effective locale index: valid explicit `saved_idx` overrides `client_tag`.
fn resolve_locale_index(
    saved_idx:   i64,
    client_tag:  const u8[:],
    codes:       const (const u8[:])[:],
    default_idx: i64,
) -> i64 {
    if saved_idx >= 0 && saved_idx < codes.len { return saved_idx; }
    return detect_locale_index(client_tag, codes, default_idx);
}

// Parses an RFC 9110 `q=<0..1[.ddd]>` quality factor into `0..1000` permille (`ok = false` if malformed).
//
// Example:
//   raw = "q=0.85" -> returns 850, true
//   raw = "q=0"    -> returns 0,   true
//   raw = "q=1.5"  -> returns 0,   false
// Invariant(rfc9110-qvalue): Parses Accept-Language q-values as integer permille 0..1000 with at most 3 fractional digits and rejects q=1 with non-zero fraction.
// Cost: floating-point rounding drift during tie-breaking or accepting malformed weights such as q=1.5.
fn parse_q_permille(raw: const u8[:]) -> i64, bool {
    var i = skip_tag_ws(raw, 0);
    guard i + 2 < raw.len && (raw[i] == 'q' || raw[i] == 'Q') else { return 0, false; }
    i = skip_tag_ws(raw, i + 1);
    guard i < raw.len && raw[i] == '=' else { return 0, false; }
    i = skip_tag_ws(raw, i + 1);
    guard i < raw.len else { return 0, false; }
    if raw[i] == '1' { return parse_q_one_tail(raw, i + 1); }
    guard raw[i] == '0' else { return 0, false; }
    return parse_q_zero_tail(raw, i + 1);
}

fn parse_q_zero_tail(raw: const u8[:], start: i64) -> i64, bool {
    var i = start;
    if i >= raw.len || is_tag_ws(raw[i]) {
        guard skip_tag_ws(raw, i) == raw.len else { return 0, false; }
        return 0, true;
    }
    guard raw[i] == '.' else { return 0, false; }
    i++;
    var weight: i64 = 0;
    var scale:  i64 = 100;
    var digits: i64 = 0;
    while i < raw.len && raw[i] >= '0' && raw[i] <= '9' {
        guard digits < 3 else { return 0, false; }
        weight += (raw[i] - '0') * scale;
        scale /= 10;
        digits++;
        i++;
    }
    i = skip_tag_ws(raw, i);
    guard digits > 0 && i == raw.len else { return 0, false; }
    return weight, true;
}

fn parse_q_one_tail(raw: const u8[:], start: i64) -> i64, bool {
    var i = start;
    if i < raw.len && raw[i] == '.' {
        i++;
        var digits: i64 = 0;
        while i < raw.len && raw[i] == '0' {
            guard digits < 3 else { return 0, false; }
            digits++;
            i++;
        }
        guard digits > 0 else { return 0, false; }
    }
    i = skip_tag_ws(raw, i);
    guard i == raw.len else { return 0, false; }
    return 1000, true;
}

// Quirk(rfc9110-qzero): Treats q=0 and malformed q parameters as rejected items returning -1 instead of defaulting to q=1000.
// Cost: languages explicitly suppressed with q=0 would remain eligible when no higher-weighted match exists.
fn parse_accept_item(
    item:  const u8[:],
    codes: const (const u8[:])[:],
) -> i64, i64, i64 {
    var semi: i64 = 0;
    while semi < item.len && item[semi] != ';' {
        semi++;
    }
    var end = semi;
    while end > 0 && is_tag_ws(item[end - 1]) {
        end--;
    }
    let tag = item[..end];
    var q: i64 = 1000;
    if semi < item.len {
        let parsed_q, ok_q = parse_q_permille(item[semi + 1..]);
        guard ok_q && parsed_q > 0 else { return -1, 0, 0; }
        q = parsed_q;
    }
    var best_idx: i64 = -1;
    var best_len: i64 = 0;
    for i in 0..codes.len {
        if codes[i].len > best_len && tag_matches_prefix(tag, codes[i]) {
            best_idx = i;
            best_len = codes[i].len;
        }
    }
    return best_idx, best_len, q;
}

// Selects the preferred locale index from an HTTP `Accept-Language` header (RFC 9110 Section 12.5.4).
// Higher `q` weight wins, then longer matching tag prefix, then earlier header position.
//
// Example:
//   header = "fr;q=0.5, en-US;q=0.9, ru;q=0.8", codes = ["ru", "en"], default_idx = 0 -> returns 1
fn detect_accept_language(
    header:      const u8[:],
    codes:       const (const u8[:])[:],
    default_idx: i64,
) -> i64 {
    var best_idx: i64 = -1;
    var best_q:   i64 = 0;
    var best_len: i64 = 0;
    var pos:      i64 = 0;
    while pos < header.len {
        var comma = pos;
        while comma < header.len && header[comma] != ',' {
            comma++;
        }
        let idx, tag_len, q = parse_accept_item(header[pos..comma], codes);
        if idx >= 0 && (q > best_q || (q == best_q && tag_len > best_len)) {
            best_idx = idx;
            best_q = q;
            best_len = tag_len;
        }
        pos = comma + 1;
    }
    if best_idx >= 0 { return best_idx; }
    return default_idx;
}
