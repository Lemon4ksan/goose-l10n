// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// RUN: goose %s | %FileCheck %s

import std;
import l10n from "..";

fn main() {
    let msgs: const u8[:][2] = ["hi", "hello %1$@"];
    assert(l10n::select_msg_at(msgs[..], 0) == "hi");
    assert(l10n::select_msg_at(msgs[..], 9) == "");

    // 6-slot plural table: [Zero, One, Two, Few, Many, Other]
    let plurals: const u8[:][12] = [
        "No files", "%1$lld file", "", "", "", "%1$lld files",
        "Zero", "One", "Two", "%1$lld Few", "%1$lld Many", "%1$lld Other",
    ];
    assert(l10n::select_plural_at(plurals[..], 0, "en", 0) == "No files");
    assert(l10n::select_plural_at(plurals[..], 0, "en", 1) == "%1$lld file");
    assert(l10n::select_plural_at(plurals[..], 0, "en", 3) == "%1$lld files");
    assert(l10n::select_plural_at(plurals[..], 1, "ar", 2) == "Two");
    assert(l10n::select_plural_at(plurals[..], 1, "ar", 15) == "%1$lld Many");

    var out: u8[..32] = [];
    assert(l10n::fmt_msg_at(msgs[..], 1, [l10n::arg_s("Goose")][..], out));
    assert(out[..] == "hello Goose");

    out.clear();
    assert(l10n::fmt_plural_at(plurals[..], 1, "ar", [l10n::arg_i(5)][..], out));
    assert(out[..] == "5 Few");
    assert(!l10n::fmt_plural_at(plurals[..], 1, "ar", [l10n::arg_s("bad")][..], out));
    assert(out[..] == "5 Few");

    // CHECK: lookup_ok=true
    print("lookup_ok=true\n");
}
