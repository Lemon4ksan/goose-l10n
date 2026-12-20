# Task runner for goose-l10n

set windows-shell := ["powershell.exe", "-NoLogo", "-ExecutionPolicy", "Bypass", "-Command"]

default:
    @just --list --unsorted

# Regenerate the example catalog from examples/Localizable.xcstrings
gen-example:
    python tools/xcstrings_gen.py --input examples/Localizable.xcstrings --locales en,ru,ar --namespace catalog --l10n-import "../.." --copyright "Copyright (c) 2026 Lemon4ksan" --out-goose examples/catalog/catalog.goose --strict

# Verify example catalog matches Localizable.xcstrings strictly and run Python unit tests
gen-check:
    python tools/xcstrings_gen.py --input examples/Localizable.xcstrings --locales en,ru,ar --namespace catalog --l10n-import "../.." --copyright "Copyright (c) 2026 Lemon4ksan" --out-goose examples/catalog/catalog.goose --strict --check
    python -m unittest tools/test_xcstrings_gen.py

# Regenerate docs/internals.md from source logbook annotations
logbook:
    python tools/logbook.py

# Validate source logbook tags and verify docs/internals.md matches generated output
logbook-check:
    python tools/logbook.py --check

# Check formatting, logbook, and SPDX license headers locally
lint: gen-check logbook-check
    goose format --check .
    python tools/licensing.py --check

# Format all Goose source files in place
fmt:
    goose format .

# Typecheck package, example, and tests on remote laptop (via laptop-run)
check: lint
    laptop-run -- goose check --stacks --stats l10n.goose
    laptop-run -- goose check --stacks examples/hello_l10n.goose
    laptop-run -- goose-lit check .

# Run full LIT suite and G-CRAP complexity gate
test: check
    laptop-run -- goose-lit tests
    laptop-run -- goose-lit gate . 25
    laptop-run -- goose-lit crap . --threshold 25.0
