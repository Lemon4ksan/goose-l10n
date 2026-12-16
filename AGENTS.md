# Development notes for goose-l10n

## Package rules

- Keep `l10n.goose` and `core/*.goose` strictly `std`-only (no C shims, no
  external Goose package dependencies, no global mutable state, no heap/data
  stack allocations in hot runtime functions) so the package compiles on both
  native targets and freestanding `wasm32`.
- Keep all CLDR plural tables aligned to the 6-slot stride
  `[Zero, One, Two, Few, Many, Other]` (`l10n::PLURAL_SLOT_COUNT = 6`).
- Maintain transactional out-buffer guarantees in `format_template`: on any
  placeholder mismatch, out-of-range index, or capacity exhaustion, restore
  `out.len` via `defer` rollback and return `false`.
- Avoid global UFCS extensions (such as `::try_push`) in `l10n` so consumers
  combining `goose-l10n` with `goose-wing` never hit UFCS collisions.

## Verification

Run `just test` (which validates generated examples, Python unit tests,
`goose format --check .`, SPDX license headers, stack/stats checks, `goose-lit`
suites, and G-CRAP complexity gate `<= 25`).
