# goose-l10n

[![Goose Language](https://img.shields.io/badge/lang-goose-blue.svg?style=flat-square)](https://github.com/aardappel/goose)
[![License](https://img.shields.io/badge/license-Apache%202.0-lightgrey.svg?style=flat-square)](LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/Lemon4ksan/goose-l10n/ci.yml?branch=main&style=flat-square)](https://github.com/Lemon4ksan/goose-l10n/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Lemon4ksan/goose-l10n?style=flat-square)](https://github.com/Lemon4ksan/goose-l10n/releases)

Zero-allocation localization runtime and Xcode String Catalog (`.xcstrings`)
code generator for the [Goose programming language](https://github.com/aardappel/goose)
(`v2026.5+`; Linux x64, macOS arm64, Windows x64, and `wasm32`) and TypeScript.

- Pure Goose (`std`-only, zero C shims, zero dynamic allocations on hot paths),
  compilable for native targets and `wasm32`.
- Full 6-category CLDR cardinal plural rules (`Zero`, `One`, `Two`, `Few`,
  `Many`, `Other`).
- Transactional Xcode printf-style formatting (`%@`, `%lld`, positional `%1$@`,
  `%2$lld`, `%%`) with rollback on destination buffer overflow or argument
  mismatch.
- BCP-47 / POSIX subtag detection and RFC 9110 weighted `Accept-Language`
  negotiation.
- Build-time `.xcstrings` validator and generator (`tools/xcstrings_gen.py`)
  for `.rodata` Goose tables and typed TypeScript catalogs.

## Layout

- [`l10n.goose`](l10n.goose) - Package entrypoint (`namespace l10n;`).
- [`core/locale.goose`](core/locale.goose) - Subtag matching, locale lookup,
  and `Accept-Language` parser.
- [`core/plural.goose`](core/plural.goose) - 6-slot `PluralForm` rules across
  Slavic, Arabic, Welsh, Baltic, Romance, Germanic, and East Asian languages.
- [`core/format.goose`](core/format.goose) - Transactional `format_template`
  for both fixed `u8[..N]` and growable `u8[>..]` buffers.
- [`core/lookup.goose`](core/lookup.goose) - Slice table lookup helpers
  (`select_msg_at`, `select_plural_at`, `fmt_msg_at`, `fmt_plural_at`).
- [`tools/xcstrings_gen.py`](tools/xcstrings_gen.py) - Validator and Goose/TS
  code generator for `.xcstrings`.
- [`ts/xcstrings.ts`](ts/xcstrings.ts) - Matching 6-slot CLDR and Xcode printf
  runtime for TypeScript frontends.
- [`examples/hello_l10n.goose`](examples/hello_l10n.goose) - Minimal runnable
  catalog example.

## Quick start

Import `"github.com/Lemon4ksan/goose-l10n@v0.1.0"` in a Goose package:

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

Generate `.rodata` Goose tables and typed TypeScript catalogs from an `.xcstrings` file:

```sh
python tools/xcstrings_gen.py \
  --input locales/Localizable.xcstrings \
  --locales en,ru,ar \
  --out-goose i18n/catalog_gen.goose \
  --out-ts-dir web/src/i18n \
  --strict
```

Run verification:

```sh
just test
```

## License

`goose-l10n` uses the Apache License, Version 2.0. See [LICENSE](LICENSE) for
details.

Copyright (c) 2026 Lemon4ksan (Komolov Arsenii).
