// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 Lemon4ksan

// Transactional Xcode printf-style template renderer (`%@`, `%lld`, `%1$@`, `%2$lld`, `%%`).
namespace l10n;

import std;

// Single typed formatting argument passed to `format_template`.
struct FormatArg {
    is_int:  bool        = false,
    str_val: const u8[:] = "",
    int_val: i64         = 0,
}

// Wraps a UTF-8 byte slice as a `%@` string formatting argument.
fn arg_s(s: const u8[:]) -> FormatArg {
    return FormatArg { is_int: false, str_val: s, int_val: 0 };
}

// Wraps a signed 64-bit integer as a `%lld` formatting argument.
fn arg_i(n: i64) -> FormatArg {
    return FormatArg { is_int: true, str_val: "", int_val: n };
}

fn buf_push<B>(out: B&, b: u8) -> bool {
    guard out.len >= 0 && out.len < out.cap else { return false; }
    out.push(b);
    return true;
}

fn buf_push(out: u8[>..]&, b: u8) -> bool {
    out.push(b);
    return true;
}

// Defense(bounds-overflow): Checks s.len <= out.cap - out.len instead of adding out.len + s.len before appending to bounded buffers.
// Cost: signed i64 overflow or fixed-buffer push panic on oversized slice arguments.
fn buf_append<B>(out: B&, s: const u8[:]) -> bool {
    guard out.len >= 0 && out.len <= out.cap && s.len >= 0 && s.len <= out.cap - out.len else {
        return false;
    }
    out.append(s);
    return true;
}

fn buf_append(out: u8[>..]&, s: const u8[:]) -> bool {
    out.append(s);
    return true;
}

// Invariant(file:core/plural.goose#L34): Converts signed integers via abs_count_u64 into unsigned magnitude before digit extraction in a 24-byte buffer.
// Cost: signed negation abort on i64 minimum (-9223372036854775808) in debug builds.
fn buf_append_i64<B>(val: i64, out: B&) -> bool {
    var tmp: u8[24] = [0; 24];
    var pos: i64    = 24;
    if val == 0 {
        pos--;
        tmp[pos] = '0';
    } else {
        var mag = abs_count_u64(val);
        while mag > 0 {
            guard pos > 0 else { return false; }
            pos--;
            tmp[pos] = (('0' as u64) + (mag % 10)) as! u8;
            mag /= 10;
        }
        if val < 0 {
            guard pos > 0 else { return false; }
            pos--;
            tmp[pos] = '-';
        }
    }
    let slice: const u8[:] = tmp[pos..];
    return buf_append(out, slice);
}

// Defense(index-overflow): Caps positional parameter parsing at 65536 before each multiply-add step and rejects 0 before subtracting 1.
// Cost: u64 wrap-around to valid small indices or index underflow on crafted templates such as %0$@.
fn parse_pos_arg_prefix(tmpl: const u8[:], cur: i64&) -> i64, bool {
    guard cur < tmpl.len && tmpl[cur] >= '0' && tmpl[cur] <= '9' else {
        return -1, true;
    }
    var pos_val: u64 = 0;
    while cur < tmpl.len && tmpl[cur] >= '0' && tmpl[cur] <= '9' {
        guard pos_val <= 65536 else { return -1, false; }
        pos_val = pos_val * 10 + (tmpl[cur] - '0');
        cur++;
    }
    guard cur < tmpl.len && tmpl[cur] == '$' else { return -1, false; }
    guard pos_val >= 1 && pos_val <= 65536 else { return -1, false; }
    cur++;
    return (pos_val - 1) as! i64, true;
}

// Parses one `%` conversion specifier at `idx` (`tmpl[idx] == '%'`), advancing `idx` past it.
// Returns `(arg_idx, is_int, is_literal_percent, ok)`. `arg_idx == -1` denotes sequential order.
//
// Example:
//   tmpl = "%2$lld items", idx = 0 -> returns 1, true, false, true (idx = 6)
//   tmpl = "%%",           idx = 0 -> returns -1, false, true, true (idx = 2)
fn parse_format_spec(tmpl: const u8[:], idx: i64&) -> i64, bool, bool, bool {
    guard idx >= 0 && idx < tmpl.len && tmpl[idx] == '%' else {
        return -1, false, false, false;
    }
    var cur = idx + 1;
    guard cur < tmpl.len else { return -1, false, false, false; }
    if tmpl[cur] == '%' {
        idx = cur + 1;
        return -1, false, true, true;
    }
    let arg_idx, ok_pos = parse_pos_arg_prefix(tmpl, cur);
    guard ok_pos else { return -1, false, false, false; }
    guard cur < tmpl.len else { return -1, false, false, false; }
    if tmpl[cur] == '@' {
        idx = cur + 1;
        return arg_idx, false, false, true;
    }
    let tail = tmpl[cur..];
    if tail.len >= 3 && tail[..3] == "lld" {
        idx = cur + 3;
        return arg_idx, true, false, true;
    }
    return -1, false, false, false;
}

fn append_format_arg<B>(arg: const FormatArg&, expect_int: bool, out: B&) -> bool {
    guard arg.is_int == expect_int else { return false; }
    if expect_int { return buf_append_i64(arg.int_val, out); }
    return buf_append(out, arg.str_val);
}

inline fn format_percent_step<B>(
    tmpl:    const u8[:],
    idx:     i64&,
    seq_idx: i64&,
    args:    const FormatArg[:],
    out:     B&,
) -> bool {
    let pos_idx, is_int, is_pct, ok_spec = parse_format_spec(tmpl, idx);
    guard ok_spec else { return false; }
    if is_pct {
        let pct: u8 = '%';
        return buf_push(out, pct);
    }
    var target = pos_idx;
    if target < 0 {
        target = seq_idx;
        seq_idx++;
    }
    guard target >= 0 && target < args.len else { return false; }
    return append_format_arg(args[target], is_int, out);
}

// Formats an Xcode `.xcstrings` template string into bounded or growable byte buffer `out`.
// On placeholder mismatch or destination overflow, rolls `out` back to its entry length.
//
// Example:
//   tmpl = "%2$@ #%1$lld", args = [arg_i(3), arg_s("Room")] -> appends "Room #3", returns true
// Invariant(transactional-rollback): Captures entry out.len and rolls back via defer unless the full template parses and fits without error.
// Cost: partial formatted output remains appended to caller buffers after overflow or malformed specifiers.
fn format_template<B>(tmpl: const u8[:], args: const FormatArg[:], out: B&) -> bool {
    let saved_len = out.len;
    var committed = false;
    defer if !committed { out.resize(saved_len, 0); };

    var seq_idx: i64 = 0;
    var i:       i64 = 0;
    while i < tmpl.len {
        let b = tmpl[i];
        if b != '%' {
            guard buf_push(out, b) else { return false; }
            i++;
        } else {
            guard format_percent_step(tmpl, i, seq_idx, args, out) else { return false; }
        }
    }
    committed = true;
    return true;
}
