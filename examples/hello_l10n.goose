// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// Minimal example showing generated `.xcstrings` catalog lookup and formatting.
import std;
import l10n from "..";
import catalog from "./catalog";

fn main() {
    var out: u8[>..] = [];

    let g_args: l10n::FormatArg[2] = [l10n::arg_s("Goose"), l10n::arg_i(85)];
    assert(catalog::fmt(catalog::Locale.Ru, catalog::MsgKey.DemoGreeting, g_args[..], out));
    print("ru:", out[..], "\n");

    let counts: i64[5] = [0, 1, 2, 5, 105];
    for c in counts {
        out.clear();
        let p_args: l10n::FormatArg[1] = [l10n::arg_i(c)];
        assert(catalog::fmt_plural(catalog::Locale.Ar, catalog::PluralKey.DemoFiles, p_args[..], out));
        print("ar(", c, "):", out[..], "\n");
    }
}
