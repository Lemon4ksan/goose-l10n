#!/usr/bin/env python3

# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 Lemon4ksan

"""Validate Xcode .xcstrings catalogs and generate Goose and TypeScript l10n tables."""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

PLURAL_SLOTS: tuple[str, ...] = ("zero", "one", "two", "few", "many", "other")
GOOSE_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
FORMAT_SEQ_RE = re.compile(r"%(?:%|(?:([0-9]+)\$)?(@|lld))")

REQUIRED_PLURALS_BY_LANG: dict[str, tuple[str, ...]] = {
    "ar": ("zero", "one", "two", "few", "many", "other"),
    "be": ("one", "few", "many", "other"),
    "bs": ("one", "few", "other"),
    "cs": ("one", "few", "other"),
    "cy": ("zero", "one", "two", "few", "many", "other"),
    "de": ("one", "other"),
    "en": ("one", "other"),
    "es": ("one", "other"),
    "fr": ("one", "other"),
    "hr": ("one", "few", "other"),
    "id": ("other",),
    "it": ("one", "other"),
    "ja": ("other",),
    "ka": ("other",),
    "ko": ("other",),
    "lt": ("one", "few", "other"),
    "lv": ("zero", "one", "other"),
    "mo": ("one", "few", "other"),
    "nl": ("one", "other"),
    "pl": ("one", "few", "many", "other"),
    "pt": ("one", "other"),
    "ro": ("one", "few", "other"),
    "ru": ("one", "few", "many", "other"),
    "sk": ("one", "few", "other"),
    "sr": ("one", "few", "other"),
    "sv": ("one", "other"),
    "th": ("other",),
    "tr": ("one", "other"),
    "uk": ("one", "few", "many", "other"),
    "vi": ("other",),
    "zh": ("other",),
}


@dataclass(frozen=True)
class GenConfig:
    """Configuration for `.xcstrings` validation and Goose/TypeScript emission."""

    input_path: Path
    locales: tuple[str, ...] = ()
    default_locale: str = ""
    namespace: str = "i18n"
    l10n_import: str = "github.com/Lemon4ksan/goose-l10n@v0.1.0"
    locale_type: str = ""
    locale_import: str = ""
    msg_enum: str = "MsgKey"
    plural_enum: str = "PluralKey"
    emit_fmt: bool = True
    emit_ts_runtime: bool = False
    goose_exclude_prefixes: tuple[str, ...] = ()
    ts_include_prefixes: tuple[str, ...] = ()
    ts_shared_keys: frozenset[str] = field(default_factory=frozenset)
    out_goose: Path | None = None
    out_ts_dir: Path | None = None
    banner_source: str = "tools/xcstrings_gen.py"
    copyright_line: str = ""
    strict: bool = False


class CatalogError(ValueError):
    """Raised when an `.xcstrings` input violates schema, placeholder, or key rules."""


def primary_lang(tag: str) -> str:
    return tag.replace("_", "-").split("-", 1)[0].strip().lower()


def required_plural_slots(loc: str) -> tuple[str, ...]:
    return REQUIRED_PLURALS_BY_LANG.get(primary_lang(loc), ("one", "other"))


def key_to_pascal(key: str) -> str:
    parts = [p for p in re.split(r"[._-]+", key) if p]
    if not parts:
        raise CatalogError(f"Empty key after identifier split: {key!r}")
    ident = "".join(p[:1].upper() + p[1:] for p in parts)
    if ident[0].isdigit():
        ident = "K" + ident
    if not GOOSE_IDENT_RE.match(ident):
        raise CatalogError(f"Key {key!r} produces invalid Goose identifier {ident!r}")
    return ident


def locale_to_variant(loc: str) -> str:
    return key_to_pascal(loc.replace("-", "_"))


def locale_to_const(loc: str) -> str:
    return re.sub(r"[^A-Za-z0-9]+", "_", loc).strip("_").upper()


def escape_goose_str(s: str) -> str:
    out: list[str] = ['"']
    for ch in s:
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif ord(ch) < 0x20:
            out.append(f"\\x{ord(ch):02x}")
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def parse_placeholders(template: str, context: str) -> dict[int, str]:
    """Validate printf placeholders and return `{1_based_pos: '@' | 'lld'}`."""
    seen: dict[int, str] = {}
    uses_pos = False
    uses_seq = False
    seq_idx = 0
    pos = 0
    while pos < len(template):
        pct = template.find("%", pos)
        if pct < 0:
            break
        m = FORMAT_SEQ_RE.match(template, pct)
        if not m:
            snippet = template[pct : pct + 12]
            raise CatalogError(f"{context}: unsupported format specifier near {snippet!r}")
        raw_pos, kind = m.group(1), m.group(2)
        pos = m.end()
        if kind is None:
            continue
        if raw_pos is not None:
            arg_idx = int(raw_pos)
            if arg_idx < 1 or arg_idx > 64:
                raise CatalogError(f"{context}: positional index %{raw_pos}${kind} out of 1..64")
            uses_pos = True
        else:
            seq_idx += 1
            arg_idx = seq_idx
            uses_seq = True
        prev = seen.get(arg_idx)
        if prev is not None and prev != kind:
            raise CatalogError(
                f"{context}: argument #{arg_idx} mixes {prev} and {kind} in same template"
            )
        seen[arg_idx] = kind
    if uses_pos and uses_seq:
        raise CatalogError(f"{context}: cannot mix positional (%1$@) and sequential (%@) args")
    return seen


def validate_arg_map(arg_specs: list[dict[int, str]], is_plural: bool, key: str) -> tuple[str, ...]:
    merged: dict[int, str] = {}
    if is_plural:
        merged[1] = "lld"
    for idx_map in arg_specs:
        for arg_idx, kind in idx_map.items():
            prev = merged.get(arg_idx)
            if prev is not None and prev != kind:
                raise CatalogError(
                    f"Key {key!r}: placeholder #{arg_idx} disagrees across locales/forms ({prev} vs {kind})"
                )
            merged[arg_idx] = kind
    if not merged:
        return ()
    max_arg = max(merged)
    expected = list(range(1, max_arg + 1))
    missing = [i for i in expected if i not in merged]
    if missing:
        raise CatalogError(f"Key {key!r}: non-contiguous argument indices (missing {missing})")
    return tuple(merged[i] for i in expected)


@dataclass(frozen=True)
class ParsedCatalog:
    source_lang: str
    locales: tuple[str, ...]
    default_locale: str
    messages: dict[str, dict[str, str]]
    plurals: dict[str, dict[str, tuple[str, str, str, str, str, str]]]
    msg_args: dict[str, tuple[str, ...]]
    plural_args: dict[str, tuple[str, ...]]


def discover_locales(data: dict[str, Any], cfg: GenConfig) -> tuple[str, ...]:
    if cfg.locales:
        return cfg.locales
    src = str(data.get("sourceLanguage") or "").strip()
    found: set[str] = set()
    if src:
        found.add(src)
    strings = data.get("strings", {})
    if isinstance(strings, dict):
        for entry in strings.values():
            if isinstance(entry, dict):
                locs = entry.get("localizations")
                if isinstance(locs, dict):
                    found.update(str(k) for k in locs)
    if not found:
        raise CatalogError("No locales found in catalog and none provided via --locales")
    ordered = sorted(found - ({src} if src else set()))
    return (src, *ordered) if src else tuple(ordered)


def extract_string_unit(obj: Any, context: str, strict: bool) -> str:
    su = obj.get("stringUnit") if isinstance(obj, dict) else None
    val = su.get("value") if isinstance(su, dict) else None
    if not isinstance(val, str):
        raise CatalogError(f"{context}: missing stringUnit.value")
    if strict and val == "":
        raise CatalogError(f"{context}: empty stringUnit.value in strict mode")
    if strict and su.get("state") != "translated":
        raise CatalogError(f"{context}: state must be 'translated' in strict mode")
    return val


def parse_xcstrings(data: dict[str, Any], cfg: GenConfig) -> ParsedCatalog:
    if not isinstance(data, dict) or not isinstance(data.get("strings"), dict):
        raise CatalogError("Root JSON must contain an object 'strings'")
    locales = discover_locales(data, cfg)
    src_lang = str(data.get("sourceLanguage") or locales[0])
    default_loc = cfg.default_locale or (src_lang if src_lang in locales else locales[0])
    if default_loc not in locales:
        raise CatalogError(f"default_locale {default_loc!r} is not in locales {locales}")

    messages: dict[str, dict[str, str]] = {}
    plurals: dict[str, dict[str, tuple[str, str, str, str, str, str]]] = {}
    msg_args: dict[str, tuple[str, ...]] = {}
    plural_args: dict[str, tuple[str, ...]] = {}

    strings_raw: dict[str, Any] = data["strings"]
    for key in sorted(strings_raw):
        entry = strings_raw[key]
        if not isinstance(entry, dict):
            raise CatalogError(f"Key {key!r}: entry must be an object")
        locs_raw = entry.get("localizations")
        if not isinstance(locs_raw, dict):
            raise CatalogError(f"Key {key!r}: missing 'localizations' object")

        is_plural = any(
            isinstance(locs_raw.get(loc), dict)
            and isinstance(locs_raw[loc].get("variations"), dict)
            and isinstance(locs_raw[loc]["variations"].get("plural"), dict)
            for loc in locs_raw
        )

        if not is_plural:
            loc_values: dict[str, str] = {}
            parsed_specs: list[dict[int, str]] = []
            for loc in locales:
                loc_obj = locs_raw.get(loc)
                if loc_obj is None:
                    if cfg.strict:
                        raise CatalogError(f"Key {key!r}: missing localization for {loc!r}")
                    fallback_obj = locs_raw.get(default_loc) or locs_raw.get(src_lang)
                    if not isinstance(fallback_obj, dict):
                        raise CatalogError(f"Key {key!r}: missing fallback localization")
                    loc_obj = fallback_obj
                val = extract_string_unit(loc_obj, f"Key {key!r} ({loc})", cfg.strict)
                parsed_specs.append(parse_placeholders(val, f"{key}[{loc}]"))
                loc_values[loc] = val
            messages[key] = loc_values
            msg_args[key] = validate_arg_map(parsed_specs, False, key)
            continue

        loc_plurals: dict[str, tuple[str, str, str, str, str, str]] = {}
        parsed_specs = []
        for loc in locales:
            loc_obj = locs_raw.get(loc)
            if loc_obj is None:
                if cfg.strict:
                    raise CatalogError(f"Plural key {key!r}: missing localization for {loc!r}")
                loc_obj = locs_raw.get(default_loc) or locs_raw.get(src_lang)
            if not isinstance(loc_obj, dict):
                raise CatalogError(f"Plural key {key!r} ({loc}): missing localization object")
            pl_map = loc_obj.get("variations", {}).get("plural")
            if not isinstance(pl_map, dict):
                raise CatalogError(f"Plural key {key!r} ({loc}): missing variations.plural")
            if "other" not in pl_map:
                raise CatalogError(f"Plural key {key!r} ({loc}): missing required 'other' form")
            if cfg.strict:
                req = required_plural_slots(loc)
                miss = [f for f in req if f not in pl_map]
                if miss:
                    raise CatalogError(
                        f"Plural key {key!r} ({loc}): missing CLDR forms {miss} in strict mode"
                    )
            slots: list[str] = []
            for slot in PLURAL_SLOTS:
                slot_obj = pl_map.get(slot)
                if slot_obj is None:
                    slots.append("")
                    continue
                val = extract_string_unit(slot_obj, f"Plural key {key!r} ({loc}.{slot})", cfg.strict)
                slot_spec = parse_placeholders(val, f"{key}[{loc}.{slot}]")
                if slot == "other" and slot_spec.get(1) != "lld":
                    raise CatalogError(
                        f"Plural key {key!r} ({loc}.other): must use '%1$lld' or '%lld' for count"
                    )
                parsed_specs.append(slot_spec)
                slots.append(val)
            loc_plurals[loc] = (slots[0], slots[1], slots[2], slots[3], slots[4], slots[5])
        plurals[key] = loc_plurals
        plural_args[key] = validate_arg_map(parsed_specs, True, key)

    check_unique_variants([k for k in messages if include_in_goose(k, cfg)], cfg.msg_enum)
    check_unique_variants([k for k in plurals if include_in_goose(k, cfg)], cfg.plural_enum)

    return ParsedCatalog(
        source_lang=src_lang,
        locales=locales,
        default_locale=default_loc,
        messages=messages,
        plurals=plurals,
        msg_args=msg_args,
        plural_args=plural_args,
    )


def include_in_goose(key: str, cfg: GenConfig) -> bool:
    return not any(key.startswith(pfx) for pfx in cfg.goose_exclude_prefixes)


def include_in_ts(key: str, cfg: GenConfig) -> bool:
    if not cfg.ts_include_prefixes and not cfg.ts_shared_keys:
        return True
    return key in cfg.ts_shared_keys or any(key.startswith(pfx) for pfx in cfg.ts_include_prefixes)


def check_unique_variants(keys: list[str], kind: str) -> list[tuple[str, str]]:
    seen: dict[str, str] = {}
    out: list[tuple[str, str]] = []
    for key in keys:
        ident = key_to_pascal(key)
        prev = seen.get(ident)
        if prev is not None:
            raise CatalogError(
                f"{kind} enum collision: {prev!r} and {key!r} both map to {ident!r}"
            )
        seen[ident] = key
        out.append((key, ident))
    return out


def render_goose_catalog(cat: ParsedCatalog, cfg: GenConfig) -> str:
    msg_keys = [k for k in sorted(cat.messages) if include_in_goose(k, cfg)]
    plural_keys = [k for k in sorted(cat.plurals) if include_in_goose(k, cfg)]
    msg_pairs = check_unique_variants(msg_keys, cfg.msg_enum)
    plural_pairs = check_unique_variants(plural_keys, cfg.plural_enum)

    custom_locale = cfg.locale_type.strip()
    loc_type = custom_locale or "Locale"
    locale_variants = [(loc, locale_to_variant(loc), locale_to_const(loc)) for loc in cat.locales]

    lines: list[str] = [
        "// SPDX-License-Identifier: Apache-2.0",
        *(["// " + cfg.copyright_line] if cfg.copyright_line else []),
        f"// Code generated by {cfg.banner_source} from {cfg.input_path.name}; DO NOT EDIT.",
        "",
        f"namespace {cfg.namespace};",
        "",
        "import std;",
        f'import l10n from "{cfg.l10n_import}";',
    ]
    if custom_locale and cfg.locale_import:
        alias = custom_locale.split("::", 1)[0]
        lines.append(f'import {alias} from "{cfg.locale_import}";')
    lines.append("")

    if not custom_locale:
        lines.append("enum Locale {")
        lines.append("    Unknown,")
        for _, var_name, _ in locale_variants:
            lines.append(f"    {var_name},")
        lines.extend(["}", ""])
        lines.append("fn locale_tag(loc: Locale) -> const u8[:] {")
        lines.append("    return match loc {")
        for loc, var_name, _ in locale_variants:
            lines.append(f"        {var_name} => {escape_goose_str(loc)},")
        lines.append(f"        Unknown => {escape_goose_str(cat.default_locale)},")
        lines.extend(["    };", "}", ""])

    if msg_pairs:
        lines.append(f"enum {cfg.msg_enum} {{")
        for _, ident in msg_pairs:
            lines.append(f"    {ident},")
        lines.extend(["}", ""])

        lines.append(f"fn msg_key_index(key: {cfg.msg_enum}) -> i64 {{")
        lines.append("    return match key {")
        for idx, (_, ident) in enumerate(msg_pairs):
            lines.append(f"        {ident} => {idx},")
        lines.extend(["    };", "}", ""])

        n_msg = len(msg_pairs)
        for loc, _, cname in locale_variants:
            lines.append(f"const MSG_{cname}: const u8[:][{n_msg}] = [")
            for k, _ in msg_pairs:
                lines.append(f"    {escape_goose_str(cat.messages[k][loc])},")
            lines.extend(["];", ""])

        lines.append(f"fn tr(loc: {loc_type}, key: {cfg.msg_enum}) -> const u8[:] {{")
        lines.append("    let idx = msg_key_index(key);")
        lines.append("    return match loc {")
        for _, var_name, cname in locale_variants:
            lines.append(f"        {var_name} => l10n::select_msg_at(MSG_{cname}[..], idx),")
        def_cname = locale_to_const(cat.default_locale)
        lines.append(f"        Unknown => l10n::select_msg_at(MSG_{def_cname}[..], idx),")
        lines.extend(["    };", "}", ""])

    if plural_pairs:
        lines.append(f"enum {cfg.plural_enum} {{")
        for _, ident in plural_pairs:
            lines.append(f"    {ident},")
        lines.extend(["}", ""])

        lines.append(f"fn plural_key_index(key: {cfg.plural_enum}) -> i64 {{")
        lines.append("    return match key {")
        for idx, (_, ident) in enumerate(plural_pairs):
            lines.append(f"        {ident} => {idx},")
        lines.extend(["    };", "}", ""])

        n_slots = len(plural_pairs) * len(PLURAL_SLOTS)
        for loc, _, cname in locale_variants:
            lines.append(f"const PLURAL_{cname}: const u8[:][{n_slots}] = [")
            for k, _ in plural_pairs:
                for val in cat.plurals[k][loc]:
                    lines.append(f"    {escape_goose_str(val)},")
            lines.extend(["];", ""])

        lines.append(
            f"fn tr_plural(loc: {loc_type}, key: {cfg.plural_enum}, count: i64) -> const u8[:] {{"
        )
        lines.append("    let idx = plural_key_index(key);")
        lines.append("    return match loc {")
        for loc, var_name, cname in locale_variants:
            tag = escape_goose_str(loc)
            lines.append(
                f"        {var_name} => l10n::select_plural_at(PLURAL_{cname}[..], idx, {tag}, count),"
            )
        def_cname = locale_to_const(cat.default_locale)
        def_tag = escape_goose_str(cat.default_locale)
        lines.append(
            f"        Unknown => l10n::select_plural_at(PLURAL_{def_cname}[..], idx, {def_tag}, count),"
        )
        lines.extend(["    };", "}", ""])

    if cfg.emit_fmt and msg_pairs:
        lines.extend([
            f"fn fmt<B>(loc: {loc_type}, key: {cfg.msg_enum}, args: const l10n::FormatArg[:], out: B&) -> bool {{",
            "    return l10n::format_template(tr(loc, key), args, out);",
            "}",
            "",
        ])
    if cfg.emit_fmt and plural_pairs:
        lines.extend([
            f"fn fmt_plural<B>(loc: {loc_type}, key: {cfg.plural_enum}, args: const l10n::FormatArg[:], out: B&) -> bool {{",
            "    guard args.len >= 1 && args[0].is_int else { return false; }",
            "    return l10n::format_template(tr_plural(loc, key, args[0].int_val), args, out);",
            "}",
            "",
        ])

    return "\n".join(lines).rstrip() + "\n"


def ts_arg_tuple(kinds: tuple[str, ...]) -> str:
    if not kinds:
        return "readonly []"
    mapped = ["number" if k == "lld" else "string" for k in kinds]
    return "readonly [" + ", ".join(mapped) + "]"


def render_ts_types(cat: ParsedCatalog, cfg: GenConfig) -> str:
    msg_keys = [k for k in sorted(cat.messages) if include_in_ts(k, cfg)]
    plural_keys = [k for k in sorted(cat.plurals) if include_in_ts(k, cfg)]
    loc_union = " | ".join(json.dumps(loc) for loc in cat.locales)

    lines: list[str] = [
        "// SPDX-License-Identifier: Apache-2.0",
        *(["// " + cfg.copyright_line] if cfg.copyright_line else []),
        f"// Code generated by {cfg.banner_source} from {cfg.input_path.name}; DO NOT EDIT.",
        "",
        f"export type SupportedLocale = {loc_union};",
        "export type PluralSlotTuple = readonly [string, string, string, string, string, string];",
        "",
        "export interface MsgArgsMap {",
    ]
    for k in msg_keys:
        lines.append(f"  {json.dumps(k)}: {ts_arg_tuple(cat.msg_args[k])};")
    lines.extend(["}", "", "export type MsgKey = keyof MsgArgsMap;", "", "export interface PluralArgsMap {"])
    for k in plural_keys:
        lines.append(f"  {json.dumps(k)}: {ts_arg_tuple(cat.plural_args[k])};")
    lines.extend([
        "}",
        "",
        "export type PluralKey = keyof PluralArgsMap;",
        "",
        "export interface LocaleCatalog {",
        "  readonly msg: Readonly<Record<MsgKey, string>>;",
        "  readonly plural: Readonly<Record<PluralKey, PluralSlotTuple>>;",
        "}",
        "",
    ])
    return "\n".join(lines)


def render_ts_locale_catalog(cat: ParsedCatalog, loc: str, cfg: GenConfig) -> str:
    msg_keys = [k for k in sorted(cat.messages) if include_in_ts(k, cfg)]
    plural_keys = [k for k in sorted(cat.plurals) if include_in_ts(k, cfg)]
    cname = locale_to_const(loc)

    lines: list[str] = [
        "// SPDX-License-Identifier: Apache-2.0",
        *(["// " + cfg.copyright_line] if cfg.copyright_line else []),
        f"// Code generated by {cfg.banner_source} from {cfg.input_path.name}; DO NOT EDIT.",
        "",
        "import type { LocaleCatalog } from './types_gen';",
        "",
        f"export const CATALOG_{cname}: LocaleCatalog = {{",
        "  msg: {",
    ]
    for k in msg_keys:
        lines.append(f"    {json.dumps(k)}: {json.dumps(cat.messages[k][loc], ensure_ascii=False)},")
    lines.extend(["  },", "  plural: {"])
    for k in plural_keys:
        tup = ", ".join(json.dumps(s, ensure_ascii=False) for s in cat.plurals[k][loc])
        lines.append(f"    {json.dumps(k)}: [{tup}],")
    lines.extend(["  },", "};", ""])
    return "\n".join(lines)


def ts_runtime_template_path() -> Path:
    return Path(__file__).resolve().parent.parent / "ts" / "xcstrings.ts"


def render_ts_bundle(cat: ParsedCatalog, cfg: GenConfig) -> dict[str, str]:
    bundle: dict[str, str] = {"types_gen.ts": render_ts_types(cat, cfg)}
    for loc in cat.locales:
        slug = loc.replace("-", "_").lower()
        bundle[f"catalog_{slug}_gen.ts"] = render_ts_locale_catalog(cat, loc, cfg)
    if cfg.emit_ts_runtime:
        bundle["runtime_gen.ts"] = ts_runtime_template_path().read_text(encoding="utf-8")
    return bundle


def build_outputs(cat: ParsedCatalog, cfg: GenConfig) -> dict[Path, str]:
    outputs: dict[Path, str] = {}
    if cfg.out_goose is not None:
        outputs[cfg.out_goose] = render_goose_catalog(cat, cfg)
    if cfg.out_ts_dir is not None:
        for rel, content in render_ts_bundle(cat, cfg).items():
            outputs[cfg.out_ts_dir / rel] = content
    return outputs


def apply_outputs(outputs: dict[Path, str], check_only: bool) -> list[Path]:
    drifted: list[Path] = []
    for path, content in outputs.items():
        current = path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.exists() else None
        if current != content:
            drifted.append(path)
            if not check_only:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content, encoding="utf-8", newline="\n")
    return drifted


def run_generation(cfg: GenConfig, check_only: bool = False) -> int:
    data = json.loads(cfg.input_path.read_text(encoding="utf-8"))
    cat = parse_xcstrings(data, cfg)
    outputs = build_outputs(cat, cfg)
    if not outputs:
        raise CatalogError("At least one of --out-goose or --out-ts-dir must be provided")
    drifted = apply_outputs(outputs, check_only=check_only)
    return len(drifted)


def load_config_from_args(argv: list[str] | None = None) -> tuple[GenConfig, bool]:
    ap = argparse.ArgumentParser(description="Validate .xcstrings and generate Goose/TS catalogs.")
    ap.add_argument("--config", type=Path, help="Optional JSON config file")
    ap.add_argument("--input", type=Path, help="Path to Localizable.xcstrings")
    ap.add_argument("--locales", help="Comma-separated ordered locale list (e.g. ru,en)")
    ap.add_argument("--default-locale", dest="default_locale", help="Fallback locale code")
    ap.add_argument("--namespace", help="Goose namespace name (default: i18n)")
    ap.add_argument("--l10n-import", dest="l10n_import", help="goose-l10n package import string")
    ap.add_argument("--locale-type", dest="locale_type", help="Custom locale type (e.g. shared::Locale)")
    ap.add_argument("--locale-import", dest="locale_import", help="Import path for custom locale type")
    ap.add_argument("--msg-enum", dest="msg_enum", help="Message key enum name (default: MsgKey)")
    ap.add_argument("--plural-enum", dest="plural_enum", help="Plural key enum name (default: PluralKey)")
    ap.add_argument("--no-fmt", action="store_true", help="Omit fmt/fmt_plural helpers in Goose output")
    ap.add_argument("--emit-ts-runtime", action="store_true", help="Copy ts/xcstrings.ts into out-ts-dir")
    ap.add_argument("--goose-exclude-prefix", action="append", default=[], help="Skip matching keys in Goose")
    ap.add_argument("--ts-include-prefix", action="append", default=[], help="Include matching keys in TS")
    ap.add_argument("--ts-shared-key", action="append", default=[], help="Include exact key in TS")
    ap.add_argument("--out-goose", type=Path, help="Generated .goose file path")
    ap.add_argument("--out-ts-dir", type=Path, help="Generated TypeScript directory")
    ap.add_argument("--banner-source", dest="banner_source", help="Generator path shown in banner")
    ap.add_argument("--copyright", dest="copyright_line", help="Optional copyright notice line in generated headers")
    ap.add_argument("--check", action="store_true", help="Fail if generated files differ")
    ap.add_argument("--strict", action="store_true", help="Enforce non-empty translations and CLDR plurals")
    args = ap.parse_args(argv)

    raw: dict[str, Any] = {}
    base_dir = Path.cwd()
    if args.config is not None:
        raw = json.loads(args.config.read_text(encoding="utf-8"))
        base_dir = args.config.resolve().parent

    def rel_path(val: str | None) -> Path | None:
        if not val:
            return None
        p = Path(val)
        return p if p.is_absolute() else (base_dir / p)

    in_path = args.input or rel_path(raw.get("input")) or Path("Localizable.xcstrings")
    locales = (
        tuple(x.strip() for x in args.locales.split(",") if x.strip())
        if args.locales
        else tuple(raw.get("locales", ()))
    )
    out_goose = args.out_goose or rel_path(raw.get("out_goose"))
    out_ts_dir = args.out_ts_dir or rel_path(raw.get("out_ts_dir"))
    goose_excl = tuple(args.goose_exclude_prefix or raw.get("goose_exclude_prefixes", ()))
    ts_incl = tuple(args.ts_include_prefix or raw.get("ts_include_prefixes", ()))
    ts_shared = frozenset(args.ts_shared_key or raw.get("ts_shared_keys", ()))
    emit_fmt = (not args.no_fmt) and bool(raw.get("emit_fmt", True))

    cfg = GenConfig(
        input_path=in_path,
        locales=locales,
        default_locale=args.default_locale or str(raw.get("default_locale", "")),
        namespace=args.namespace or str(raw.get("namespace", "i18n")),
        l10n_import=args.l10n_import or str(raw.get("l10n_import", "github.com/Lemon4ksan/goose-l10n@v0.1.0")),
        locale_type=args.locale_type if args.locale_type is not None else str(raw.get("locale_type", "")),
        locale_import=args.locale_import if args.locale_import is not None else str(raw.get("locale_import", "")),
        msg_enum=args.msg_enum or str(raw.get("msg_enum", "MsgKey")),
        plural_enum=args.plural_enum or str(raw.get("plural_enum", "PluralKey")),
        emit_fmt=emit_fmt,
        emit_ts_runtime=bool(args.emit_ts_runtime or raw.get("emit_ts_runtime", False)),
        goose_exclude_prefixes=goose_excl,
        ts_include_prefixes=ts_incl,
        ts_shared_keys=ts_shared,
        out_goose=out_goose,
        out_ts_dir=out_ts_dir,
        banner_source=args.banner_source or str(raw.get("banner_source", "tools/xcstrings_gen.py")),
        copyright_line=args.copyright_line if args.copyright_line is not None else str(raw.get("copyright", "")),
        strict=bool(args.strict or raw.get("strict", False)),
    )
    return cfg, bool(args.check)


def main(argv: list[str] | None = None) -> int:
    try:
        cfg, check_only = load_config_from_args(argv)
        data = json.loads(cfg.input_path.read_text(encoding="utf-8"))
        cat = parse_xcstrings(data, cfg)
        outputs = build_outputs(cat, cfg)
        if not outputs:
            raise CatalogError("Specify at least one of --out-goose or --out-ts-dir")
        drifted = apply_outputs(outputs, check_only=check_only)
    except (OSError, json.JSONDecodeError, CatalogError) as exc:
        print(f"xcstrings_gen error: {exc}", file=sys.stderr)
        return 1
    if check_only and drifted:
        for p in drifted:
            print(f"OUT OF DATE: {p}", file=sys.stderr)
        return 1
    verb = "Checked" if check_only else "Generated"
    print(f"{verb} {len(outputs)} file(s) from {cfg.input_path.name}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
