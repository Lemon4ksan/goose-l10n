// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// CLDR 6-category cardinal plural rules (Zero, One, Two, Few, Many, Other) without heap allocation.
namespace l10n;

import std;

// Fixed stride of plural template tables emitted per key (`[Zero, One, Two, Few, Many, Other]`).
const PLURAL_SLOT_COUNT: i64 = 6;

// Full CLDR cardinal plural categories aligned to Xcode `.xcstrings` variations.
enum PluralForm {
    Zero,
    One,
    Two,
    Few,
    Many,
    Other,
}

// Maps `PluralForm` to its zero-based index (`0..5`) in generated plural slot tables.
fn plural_form_index(form: PluralForm) -> i64 {
    return match form {
        Zero => 0,
        One => 1,
        Two => 2,
        Few => 3,
        Many => 4,
        Other => 5,
    };
}

inline fn abs_count_u64(count: i64) -> u64 {
    if count < 0 { return 0 - (count as! u64); }
    return count as! u64;
}

// Extracts the primary BCP-47 language subtag (lowercased ASCII, up to 8 bytes) into `out`.
//
// Example:
//   tag = "ru-RU" -> writes "ru" to `out`, returns 2
fn primary_lang_subtag(tag: const u8[:], out: u8[..8]&) -> i64 {
    out.clear();
    var i: i64 = 0;
    while i < tag.len && (tag[i] == ' ' || tag[i] == '\t') {
        i++;
    }
    while i < tag.len {
        let b = tag[i];
        if b == '-' || b == '_' || b == ' ' || b == '\t' { break; }
        guard out.len < out.cap else {
            out.clear();
            return 0;
        }
        out.push(ascii_lower_byte(b));
        i++;
    }
    return out.len;
}

// CLDR cardinal rule for East Slavic (`ru`, `uk`, `be`).
fn plural_east_slavic(mag: u64) -> PluralForm {
    let m10 = mag % 10;
    let m100 = mag % 100;
    if m10 == 1 && m100 != 11 { return PluralForm.One; }
    if m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) { return PluralForm.Few; }
    return PluralForm.Many;
}

// CLDR cardinal rule for Polish (`pl`).
fn plural_polish(mag: u64) -> PluralForm {
    if mag == 1 { return PluralForm.One; }
    let m10 = mag % 10;
    let m100 = mag % 100;
    if m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) { return PluralForm.Few; }
    return PluralForm.Many;
}

// CLDR cardinal integer rule for Balkan Slavic (`hr`, `sr`, `bs`).
fn plural_balkan(mag: u64) -> PluralForm {
    let m10 = mag % 10;
    let m100 = mag % 100;
    if m10 == 1 && m100 != 11 { return PluralForm.One; }
    if m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) { return PluralForm.Few; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for Czech and Slovak (`cs`, `sk`).
fn plural_czech_slovak(mag: u64) -> PluralForm {
    if mag == 1 { return PluralForm.One; }
    if mag >= 2 && mag <= 4 { return PluralForm.Few; }
    return PluralForm.Other;
}

// CLDR cardinal rule for Arabic (`ar`) exercising all 6 plural categories.
fn plural_arabic(mag: u64) -> PluralForm {
    if mag == 0 { return PluralForm.Zero; }
    if mag == 1 { return PluralForm.One; }
    if mag == 2 { return PluralForm.Two; }
    let m100 = mag % 100;
    if m100 >= 3 && m100 <= 10 { return PluralForm.Few; }
    if m100 >= 11 { return PluralForm.Many; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for Welsh (`cy`).
fn plural_welsh(mag: u64) -> PluralForm {
    if mag == 0 { return PluralForm.Zero; }
    if mag == 1 { return PluralForm.One; }
    if mag == 2 { return PluralForm.Two; }
    if mag == 3 { return PluralForm.Few; }
    if mag == 6 { return PluralForm.Many; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for Latvian (`lv`).
fn plural_latvian(mag: u64) -> PluralForm {
    let m10 = mag % 10;
    let m100 = mag % 100;
    if m10 == 0 || (m100 >= 11 && m100 <= 19) { return PluralForm.Zero; }
    if m10 == 1 && m100 != 11 { return PluralForm.One; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for Lithuanian (`lt`).
fn plural_lithuanian(mag: u64) -> PluralForm {
    let m10 = mag % 10;
    let m100 = mag % 100;
    let teen = m100 >= 11 && m100 <= 19;
    if m10 == 1 && !teen { return PluralForm.One; }
    if m10 >= 2 && m10 <= 9 && !teen { return PluralForm.Few; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for French (`fr`).
fn plural_french(mag: u64) -> PluralForm {
    if mag <= 1 { return PluralForm.One; }
    if mag % 1000000 == 0 { return PluralForm.Many; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for Romanian / Moldavian (`ro`, `mo`).
fn plural_romanian(mag: u64) -> PluralForm {
    if mag == 1 { return PluralForm.One; }
    let m100 = mag % 100;
    if mag == 0 || (m100 >= 2 && m100 <= 19) { return PluralForm.Few; }
    return PluralForm.Other;
}

// CLDR cardinal integer rule for Russian (`ru`).
fn plural_form_ru(count: i64) -> PluralForm {
    return plural_east_slavic(abs_count_u64(count));
}

// CLDR cardinal integer rule for English (`en`).
fn plural_form_en(count: i64) -> PluralForm {
    if abs_count_u64(count) == 1 { return PluralForm.One; }
    return PluralForm.Other;
}

fn is_invariant_plural_lang(lang: const u8[:]) -> bool {
    return lang == "ja" || lang == "zh" || lang == "ko" || lang == "vi" || lang == "th"
        || lang == "id" || lang == "ms" || lang == "ka" || lang == "lo" || lang == "km";
}

fn is_slavic_baltic_plural(s: const u8[:], mag: u64) -> PluralForm, bool {
    if s == "ru" || s == "uk" || s == "be" { return plural_east_slavic(mag), true; }
    if s == "pl" { return plural_polish(mag), true; }
    if s == "cs" || s == "sk" { return plural_czech_slovak(mag), true; }
    if s == "hr" || s == "sr" || s == "bs" { return plural_balkan(mag), true; }
    if s == "lv" { return plural_latvian(mag), true; }
    if s == "lt" { return plural_lithuanian(mag), true; }
    return PluralForm.Other, false;
}

fn is_non_slavic_plural(s: const u8[:], mag: u64) -> PluralForm, bool {
    if s == "ar" { return plural_arabic(mag), true; }
    if s == "cy" { return plural_welsh(mag), true; }
    if s == "fr" { return plural_french(mag), true; }
    if s == "ro" || s == "mo" { return plural_romanian(mag), true; }
    if s == "pt" || s == "hi" || s == "hy" {
        return (if mag <= 1 { PluralForm.One } else { PluralForm.Other }), true;
    }
    if is_invariant_plural_lang(s) { return PluralForm.Other, true; }
    return PluralForm.Other, false;
}

// Computes the CLDR cardinal `PluralForm` for integer `count` under language tag `lang_tag`.
// Handles negative values (`i64` min included) by taking unsigned magnitude.
//
// Example:
//   lang_tag = "ru", count = 21 -> PluralForm.One
//   lang_tag = "ru", count = 11 -> PluralForm.Many
//   lang_tag = "ar", count = 2  -> PluralForm.Two
fn plural_form(lang_tag: const u8[:], count: i64) -> PluralForm {
    var lang: u8[..8] = [];
    let _ = primary_lang_subtag(lang_tag, lang);
    let s = lang[..];
    let mag = abs_count_u64(count);
    let slavic_form, hit_slavic = is_slavic_baltic_plural(s, mag);
    if hit_slavic { return slavic_form; }
    let other_form, hit_other = is_non_slavic_plural(s, mag);
    if hit_other { return other_form; }
    return if mag == 1 { PluralForm.One } else { PluralForm.Other };
}
