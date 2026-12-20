# Agent notes for goose-l10n

NO-SLICE Tier B repo (482 prod Goose SLOC, 0 globals, 0 heap allocs). Do not add
a parallel vertical slice or rename public APIs without approval.

## Layout and build config

- `l10n.goose` (`namespace l10n;`): re-exports `core/format.goose`,
  `core/locale.goose`, `core/lookup.goose`, `core/plural.goose`.
- `l10n.build`: `exclude = ["scratch", "vendor", "tools", "bench", "ts"];`.
- `.litconfig`: `exclude = vendor/, tools/, examples/, ts/, .gemini/`,
  `ceiling = 25.0`, `bce = true`.
- `tools/xcstrings_gen.py`, `tools/test_xcstrings_gen.py`, `tools/licensing.py`,
  `tools/logbook.py`.
- `ts/xcstrings.ts`: matching TypeScript runtime.

## Package invariants

- Keep `l10n.goose` and `core/*.goose` strictly `std`-only (no C shims, no
  external deps, no mutable global `var`s, no heap/data-stack allocs in hot
  runtime functions) so native and freestanding `wasm32` builds stay clean.
- Keep CLDR plural tables aligned to the 6-slot stride
  `[Zero, One, Two, Few, Many, Other]` (`l10n::PLURAL_SLOT_COUNT = 6`).
- Keep `format_template` transactional via `defer if !committed` rollback.
- Avoid global UFCS extensions (such as `::try_push`) to prevent collisions with
  downstream packages like `goose-wing`.

## Verification commands

- Local lint and doc checks:
  - `just logbook` / `just logbook-check` (`python tools/logbook.py --check`)
  - `python tools/licensing.py --check` (uses `git ls-files`; stage new files
    first so `tools/logbook.py` is scanned; requires `Copyright (c) 2026 Lemon4ksan`)
  - `python -m unittest tools/test_xcstrings_gen.py`
  - `goose format --check .`
  - `just lint` runs `gen-check`, `logbook-check`, format, and licensing.
- Goose checks and tests:
  - `just check` and `just test` delegate directly to `laptop-run -- ...`
    (`goose check`, `goose-lit check .`, `goose-lit tests`, `gate 25`,
    `crap --threshold 25.0`). They fail on hosts without `laptop-run`.
  - When running on `laptop`, keep parallelism at `-j 4` max (or `-j 6` idle).
  - CI pins Goose `v2026.5`, `goose-lit v0.1.0`, Python `3.13`; local/laptop run
    `v2026.6-56-g5050acc1`. No `ruff` step in CI.

## Logbook contract

- Tags in `.goose`/`.c`/`.h` (excluding `vendor`, `tests`, `examples`, `bench`,
  `tools`, `scripts`, `scratch`, `docs`, `.lit`, `build`, `target`, `.gemini`):
  - `// Defense(<class>): <reason >= 15 chars> Cost: <impact >= 15 chars>`
  - `// Invariant(<ref>): <reason >= 15 chars> Cost: <impact >= 15 chars>`
  - `// Quirk(<peer/OS>): <reason >= 15 chars> Cost: <impact >= 15 chars>`
- ASCII diagrams are parsed only in lines 1-80 (`// === <title> ===` or
  `// ===` with >= 2 box/flow lines).
- Zero `if/else` narration, zero `TODO`/`FIXME`/`HACK`/`XXX`, zero AI buzzwords.
- Run `python tools/logbook.py` to regenerate LF-only `docs/internals.md`.

## Traps and scope rules

- All 5 tests in `tests/` are tiny JIT files (`// RUN: goose %s | %FileCheck %s`,
  137 SLOC total); see `docs/test_consolidation_plan.md`. Do NOT delete old
  tests until a compiled consolidated suite (`goose build -O2`) passes.
- Do NOT silence `SKIP`s, modify unrelated files, or silently fix out-of-scope
  latent bugs.
