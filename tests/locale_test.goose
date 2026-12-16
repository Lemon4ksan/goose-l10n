// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// RUN: goose %s | %FileCheck %s

import std;
import l10n from "..";

fn main() {
    // 1. BCP-47 / POSIX subtag boundary matching
    assert(l10n::tag_matches_prefix("ru", "ru"));
    assert(l10n::tag_matches_prefix("ru-RU", "ru"));
    assert(l10n::tag_matches_prefix("en_US", "en"));
    assert(l10n::tag_matches_prefix("  ZH_hans_CN", "zh-Hans"));
    assert(l10n::tag_matches_prefix("ru.UTF-8", "ru"));
    assert(!l10n::tag_matches_prefix("rux.UTF-8", "ru"));
    assert(!l10n::tag_matches_prefix("enx", "en"));
    assert(!l10n::tag_matches_prefix("", "en"));
    assert(!l10n::tag_matches_prefix("en", ""));

    // 2. Exact lookup & longest-prefix BCP-47 detection
    let codes: const u8[:][3] = ["en", "zh", "zh-Hant"];
    assert(l10n::find_locale_exact("ZH-HANT", codes[..]) == 2);
    assert(l10n::find_locale_exact("fr", codes[..]) == -1);
    assert(l10n::detect_locale_index("zh-Hant-TW", codes[..], 0) == 2);
    assert(l10n::detect_locale_index("zh-Hans-CN", codes[..], 0) == 1);
    assert(l10n::detect_locale_index("de-DE", codes[..], 0) == 0);

    // 3. Saved preference precedence over client tag
    assert(l10n::resolve_locale_index(1, "en-US", codes[..], 0) == 1);
    assert(l10n::resolve_locale_index(-1, "zh_HK", codes[..], 0) == 1);

    // 4. HTTP Accept-Language weighted selection (RFC 9110)
    let web_codes: const u8[:][2] = ["ru", "en"];
    assert(l10n::detect_accept_language("fr;q=0.4, en-GB;q=0.9, ru;q=0.8", web_codes[..], 0) == 1);
    assert(l10n::detect_accept_language("en;q=0, ru;q=0.5", web_codes[..], 1) == 0);
    assert(l10n::detect_accept_language("de-AT, es;q=0.7", web_codes[..], 0) == 0);

    let q1, ok1 = l10n::parse_q_permille("q=0.75");
    assert(ok1 && q1 == 750);
    let _, bad_q = l10n::parse_q_permille("q=1.5");
    assert(!bad_q);

    // CHECK: locale_ok=true
    print("locale_ok=true\n");
}
