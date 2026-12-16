// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// RUN: goose %s | %FileCheck %s

import std;
import l10n from "..";

fn main() {
    // East Slavic (ru / uk / be)
    assert(l10n::plural_form("ru", 0) == l10n::PluralForm.Many);
    assert(l10n::plural_form("ru-RU", 1) == l10n::PluralForm.One);
    assert(l10n::plural_form("ru", -21) == l10n::PluralForm.One);
    assert(l10n::plural_form("ru", 11) == l10n::PluralForm.Many);
    assert(l10n::plural_form("uk", 24) == l10n::PluralForm.Few);
    assert(l10n::plural_form("be", 14) == l10n::PluralForm.Many);
    assert(l10n::plural_form_ru(-9223372036854775807 - 1) == l10n::PluralForm.Many);

    // Arabic (all 6 CLDR categories)
    assert(l10n::plural_form("ar", 0) == l10n::PluralForm.Zero);
    assert(l10n::plural_form("ar-EG", 1) == l10n::PluralForm.One);
    assert(l10n::plural_form("ar", 2) == l10n::PluralForm.Two);
    assert(l10n::plural_form("ar", 3) == l10n::PluralForm.Few);
    assert(l10n::plural_form("ar", 10) == l10n::PluralForm.Few);
    assert(l10n::plural_form("ar", 11) == l10n::PluralForm.Many);
    assert(l10n::plural_form("ar", 99) == l10n::PluralForm.Many);
    assert(l10n::plural_form("ar", 100) == l10n::PluralForm.Other);
    assert(l10n::plural_form("ar", 105) == l10n::PluralForm.Few);

    // Polish, Czech, Welsh, French, East Asian
    assert(l10n::plural_form("pl", 1) == l10n::PluralForm.One);
    assert(l10n::plural_form("pl", 2) == l10n::PluralForm.Few);
    assert(l10n::plural_form("pl", 5) == l10n::PluralForm.Many);
    assert(l10n::plural_form("cs", 3) == l10n::PluralForm.Few);
    assert(l10n::plural_form("cs", 5) == l10n::PluralForm.Other);
    assert(l10n::plural_form("cy", 2) == l10n::PluralForm.Two);
    assert(l10n::plural_form("cy", 6) == l10n::PluralForm.Many);
    assert(l10n::plural_form("fr", 0) == l10n::PluralForm.One);
    assert(l10n::plural_form("fr", 2) == l10n::PluralForm.Other);
    assert(l10n::plural_form("ja", 1) == l10n::PluralForm.Other);
    assert(l10n::plural_form("zh-Hans", 1) == l10n::PluralForm.Other);
    assert(l10n::plural_form_en(1) == l10n::PluralForm.One);
    assert(l10n::plural_form_en(0) == l10n::PluralForm.Other);

    // CHECK: plural_ok=true
    print("plural_ok=true\n");
}
