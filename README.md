# goose-l10n

<p>
  <a href="https://github.com/Lemon4ksan/goose-l10n/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Lemon4ksan/goose-l10n/ci.yml?branch=main&style=flat-square" alt="CI"></a>
  <a href="https://github.com/Lemon4ksan/goose-l10n/releases"><img src="https://img.shields.io/github/v/release/Lemon4ksan/goose-l10n?style=flat-square" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache%202.0-lightgrey.svg?style=flat-square" alt="License"></a>
  <a href="https://github.com/aardappel/goose"><img src="https://img.shields.io/badge/goose-v2026.5+-1f2328.svg?style=flat-square" alt="Goose"></a>
</p>

Zero-allocation localization runtime (`namespace l10n;`, `std`-only, `wasm32`-clean) and Xcode String Catalog (`.xcstrings`) code generator for [Goose](https://github.com/aardappel/goose) and TypeScript.

## Quick start

### 1. Generate `.rodata` tables from `.xcstrings`

```sh
python tools/xcstrings_gen.py \
  --input locales/Localizable.xcstrings \
  --locales en,ru,ar \
  --out-goose i18n/catalog_gen.goose \
  --out-ts-dir web/src/i18n \
  --strict
```

### 2. Format messages and CLDR plurals in Goose

```goose
import std;
import l10n from "github.com/Lemon4ksan/goose-l10n@v0.1.0";

fn main() {
    let form = l10n::plural_form("ru-RU", 21);
    assert(form == l10n::PluralForm.One);

    var out: u8[..64] = [];
    let args: l10n::FormatArg[2] = [l10n::arg_i(3), l10n::arg_s("Room")];
    assert(l10n::format_template("%2$@ #%1$lld", args[..], out));
    print(out[..], "\n");
}
```

## Features and layout

- 6-category CLDR cardinal plural rules (`Zero`, `One`, `Two`, `Few`, `Many`, `Other`) across Slavic, Arabic, Welsh, Baltic, Romance, Germanic, and East Asian languages (`core/plural.goose`).
- Transactional Xcode printf formatting (`%@`, `%lld`, positional `%1$@`, `%2$lld`, `%%`) with rollback on overflow or argument mismatch (`core/format.goose`).
- BCP-47 / POSIX subtag matching and RFC 9110 weighted `Accept-Language` negotiation (`core/locale.goose`).
- Slice lookup helpers (`core/lookup.goose`), matching TypeScript runtime (`ts/xcstrings.ts`), and runnable example (`examples/hello_l10n.goose`).

## Verification

```sh
just test
```

## License

Apache License 2.0. See [LICENSE](LICENSE).

Copyright (c) 2026 Lemon4ksan (Komolov Arsenii).
