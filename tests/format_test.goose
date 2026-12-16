// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// RUN: goose %s | %FileCheck %s

import std;
import l10n from "..";

fn main() {
    // 1. Dynamic u8[>..] sequential, reordered positional, negative and INT64_MIN integers, %%
    var out: u8[>..] = [];
    let reord: l10n::FormatArg[3] = [l10n::arg_i(3), l10n::arg_s("Room"), l10n::arg_i(-75)];
    assert(l10n::format_template("%2$@ #%1$lld (%3$lld%%)", reord[..], out));
    assert(out[..] == "Room #3 (-75%)");

    out.clear();
    let seq: l10n::FormatArg[2] = [l10n::arg_s("A"), l10n::arg_i(-9223372036854775807 - 1)];
    assert(l10n::format_template("%@=%lld", seq[..], out));
    assert(out[..] == "A=-9223372036854775808");

    // 2. Stack-bounded u8[..N] compatibility & transactional overflow rollback
    var fixed_ok: u8[..16] = [];
    let fargs: l10n::FormatArg[1] = [l10n::arg_i(42)];
    assert(l10n::format_template("v=%lld", fargs[..], fixed_ok));
    assert(fixed_ok[..] == "v=42");

    var keep: u8[..16] = [];
    keep.append("keep:");
    let big: l10n::FormatArg[1] = [l10n::arg_s("0123456789ABCDEF")];
    assert(!l10n::format_template("x=%1$@", big[..], keep));
    assert(keep[..] == "keep:");

    // 3. Mismatched types, missing args, malformed specifiers roll back cleanly
    assert(!l10n::format_template("n=%1$lld", [l10n::arg_s("bad")][..], keep));
    assert(!l10n::format_template("s=%1$@", [l10n::arg_i(1)][..], keep));
    assert(!l10n::format_template("bad=%0$@", [l10n::arg_s("x")][..], keep));
    assert(!l10n::format_template("bad=%d", [l10n::arg_i(1)][..], keep));
    assert(!l10n::format_template("tail=%", [l10n::arg_i(1)][..], keep));
    assert(keep[..] == "keep:");

    // CHECK: format_ok=true
    print("format_ok=true\n");
}
