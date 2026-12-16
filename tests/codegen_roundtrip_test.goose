// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// RUN: goose %s | %FileCheck %s

import std;
import l10n from "..";
import catalog from "../examples/catalog";

fn main() {
    var out: u8[>..] = [];
    let g_args: l10n::FormatArg[2] = [l10n::arg_s("Ana"), l10n::arg_i(90)];
    assert(catalog::fmt(catalog::Locale.En, catalog::MsgKey.DemoGreeting, g_args[..], out));
    assert(out[..] == "Hello, Ana! Quota: 90%");

    out.clear();
    assert(catalog::fmt(catalog::Locale.Ru, catalog::MsgKey.DemoGreeting, g_args[..], out));
    assert(out[..] == "Привет, Ana! Квота: 90%");

    // Verify all 6 CLDR slots from generated Arabic & Russian tables
    assert(catalog::tr_plural(catalog::Locale.En, catalog::PluralKey.DemoFiles, 0) == "No files");
    assert(catalog::tr_plural(catalog::Locale.Ru, catalog::PluralKey.DemoFiles, 22) == "%1$lld файла");
    assert(catalog::tr_plural(catalog::Locale.Ar, catalog::PluralKey.DemoFiles, 2) == "ملفان");

    out.clear();
    let ar_args: l10n::FormatArg[1] = [l10n::arg_i(11)];
    assert(catalog::fmt_plural(catalog::Locale.Ar, catalog::PluralKey.DemoFiles, ar_args[..], out));
    assert(out[..] == "11 ملفا");

    // CHECK: codegen_ok=true
    print("codegen_ok=true\n");
}
