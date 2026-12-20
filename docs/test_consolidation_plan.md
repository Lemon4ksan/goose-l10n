# Test Consolidation Plan

Status: Proposal only. Existing test files remain intact.

## Current state

`tests/` contains 5 tiny `.goose` tests (137 total code SLOC):

- `tests/codegen_roundtrip_test.goose` (imports `examples/catalog`)
- `tests/format_test.goose`
- `tests/locale_test.goose`
- `tests/lookup_test.goose`
- `tests/plural_test.goose`

Every file currently uses `// RUN: goose %s | %FileCheck %s`, which starts a
separate Goose JIT compilation per file with no build cache.

## Proposed consolidation

Merge the 5 files into one compiled suite (for example `tests/l10n_suite_test.goose`)
with a single `// RUN: goose build -O2 -o %t.exe %s` directive followed by
`// RUN: %t.exe | %FileCheck %s` (or `lit::T` subtests).

- Global state: `goose-l10n` has 0 mutable global `var` declarations across
  library and test files, so all 5 cases can execute sequentially in one
  process without reset hooks or process isolation.
- Expected effect: replaces 5 cold JIT startups with 1 `-O2` binary build and
  exercises the compiled codegen path rather than only JIT execution.
- Migration rule: keep the 5 existing files until CI and `just test` verify
  parity on the combined binary across Linux, macOS, and Windows.
