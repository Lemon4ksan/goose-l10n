// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// Zero-allocation slice lookup and formatting helpers over generated `.rodata` string tables.
namespace l10n;

import std;

// Returns the template at `key_idx` from a message table, or `""` when out of bounds.
fn select_msg_at(table: const (const u8[:])[:], key_idx: i64) -> const u8[:] {
    guard key_idx >= 0 && key_idx < table.len else { return ""; }
    return table[key_idx];
}

// Selects the matching plural template from a 6-slot `[Zero, One, Two, Few, Many, Other]` slice.
// Uses explicit `Zero` (index 0) when non-empty and `count == 0`, else falls back to CLDR -> `Other`.
fn select_plural(
    slots:    const (const u8[:])[:],
    lang_tag: const u8[:],
    count:    i64,
) -> const u8[:] {
    guard slots.len >= PLURAL_SLOT_COUNT else { return ""; }
    if count == 0 && slots[0].len > 0 { return slots[0]; }
    let idx = plural_form_index(plural_form(lang_tag, count));
    if idx >= 0 && idx < PLURAL_SLOT_COUNT && slots[idx].len > 0 {
        return slots[idx];
    }
    return slots[5];
}

// Selects a plural template from a flat 6-slot-strided table (`table.len >= (key_idx + 1) * 6`).
fn select_plural_at(
    table:    const (const u8[:])[:],
    key_idx:  i64,
    lang_tag: const u8[:],
    count:    i64,
) -> const u8[:] {
    guard key_idx >= 0 else { return ""; }
    let base = key_idx * PLURAL_SLOT_COUNT;
    guard base >= 0 && base + PLURAL_SLOT_COUNT <= table.len else { return ""; }
    return select_plural(table[base..base + PLURAL_SLOT_COUNT], lang_tag, count);
}

// Looks up message `key_idx` in `table` and formats it transactionally with `args` into `out`.
fn fmt_msg_at<B>(
    table:   const (const u8[:])[:],
    key_idx: i64,
    args:    const FormatArg[:],
    out:     B&,
) -> bool {
    guard key_idx >= 0 && key_idx < table.len else { return false; }
    return format_template(table[key_idx], args, out);
}

// Looks up plural `key_idx` using `args[0].int_val` as count (Xcode `%1$lld` rule) and formats it.
// Returns `false` without mutating `out` if `args` is empty, `args[0]` is non-int, or formatting fails.
fn fmt_plural_at<B>(
    table:    const (const u8[:])[:],
    key_idx:  i64,
    lang_tag: const u8[:],
    args:     const FormatArg[:],
    out:      B&,
) -> bool {
    guard args.len >= 1 && args[0].is_int else { return false; }
    let tmpl = select_plural_at(table, key_idx, lang_tag, args[0].int_val);
    guard tmpl.len > 0 else { return false; }
    return format_template(tmpl, args, out);
}
