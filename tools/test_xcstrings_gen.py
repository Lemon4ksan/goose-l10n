#!/usr/bin/env python3

# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 Lemon4ksan

"""Unit tests for tools/xcstrings_gen.py."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import xcstrings_gen as xg

SAMPLE_XCSTRINGS: dict[str, object] = {
    "sourceLanguage": "en",
    "version": "1.0",
    "strings": {
        "app.greeting": {
            "localizations": {
                "en": {"stringUnit": {"state": "translated", "value": "Hello, %1$@! (%2$lld%%)"}},
                "ru": {"stringUnit": {"state": "translated", "value": "Привет, %1$@! (%2$lld%%)"}},
            }
        },
        "files.count": {
            "localizations": {
                "en": {
                    "variations": {
                        "plural": {
                            "zero": {"stringUnit": {"state": "translated", "value": "No files"}},
                            "one": {"stringUnit": {"state": "translated", "value": "%1$lld file"}},
                            "other": {"stringUnit": {"state": "translated", "value": "%1$lld files"}},
                        }
                    }
                },
                "ru": {
                    "variations": {
                        "plural": {
                            "one": {"stringUnit": {"state": "translated", "value": "%1$lld файл"}},
                            "few": {"stringUnit": {"state": "translated", "value": "%1$lld файла"}},
                            "many": {"stringUnit": {"state": "translated", "value": "%1$lld файлов"}},
                            "other": {"stringUnit": {"state": "translated", "value": "%1$lld файлов"}},
                        }
                    }
                },
                "ar": {
                    "variations": {
                        "plural": {
                            "zero": {"stringUnit": {"state": "translated", "value": "لا ملفات"}},
                            "one": {"stringUnit": {"state": "translated", "value": "ملف واحد"}},
                            "two": {"stringUnit": {"state": "translated", "value": "ملفان"}},
                            "few": {"stringUnit": {"state": "translated", "value": "%1$lld ملفات"}},
                            "many": {"stringUnit": {"state": "translated", "value": "%1$lld ملفا"}},
                            "other": {"stringUnit": {"state": "translated", "value": "%1$lld ملف"}},
                        }
                    }
                },
            }
        },
        "webapp.only": {
            "localizations": {
                "en": {"stringUnit": {"state": "translated", "value": "Web %@"}},
                "ru": {"stringUnit": {"state": "translated", "value": "\u0412\u0435\u0431 %@"}},
                "ar": {"stringUnit": {"state": "translated", "value": "ويب %@"}},
            }
        },
    },
}


class XcstringsGenTests(unittest.TestCase):
    def test_validates_placeholders_and_discovers_locales(self) -> None:
        cfg = xg.GenConfig(input_path=Path("Localizable.xcstrings"), strict=True)
        cat = xg.parse_xcstrings(
            {
                "sourceLanguage": "en",
                "strings": {"files.count": SAMPLE_XCSTRINGS["strings"]["files.count"]},  # type: ignore[index]
            },
            cfg,
        )
        self.assertEqual(cat.locales, ("en", "ar", "ru"))
        self.assertEqual(cat.plural_args["files.count"], ("lld",))
        ar_slots = cat.plurals["files.count"]["ar"]
        self.assertEqual(ar_slots[0], "لا ملفات")
        self.assertEqual(ar_slots[2], "ملفان")

    def test_rejects_bad_placeholders_and_collisions(self) -> None:
        with self.assertRaises(xg.CatalogError):
            xg.parse_placeholders("bad %d", "ctx")
        with self.assertRaises(xg.CatalogError):
            xg.parse_placeholders("mix %1$@ and %@", "ctx")
        with self.assertRaises(xg.CatalogError):
            xg.parse_placeholders("zero %0$@", "ctx")
        with self.assertRaises(xg.CatalogError):
            xg.check_unique_variants(["a.b", "a_b"], "MsgKey")

        non_translated = {
            "sourceLanguage": "en",
            "strings": {
                "draft.key": {
                    "localizations": {
                        "en": {"stringUnit": {"state": "new", "value": "Draft"}},
                    }
                }
            },
        }
        xg.parse_xcstrings(non_translated, xg.GenConfig(input_path=Path("x.xcstrings"), strict=False))
        with self.assertRaises(xg.CatalogError):
            xg.parse_xcstrings(non_translated, xg.GenConfig(input_path=Path("x.xcstrings"), strict=True))

    def test_rejects_type_mismatch_and_hole(self) -> None:
        bad_mismatch = {
            "sourceLanguage": "en",
            "strings": {
                "bad.key": {
                    "localizations": {
                        "en": {"stringUnit": {"value": "%@"}},
                        "ru": {"stringUnit": {"value": "%lld"}},
                    }
                }
            },
        }
        with self.assertRaises(xg.CatalogError):
            xg.parse_xcstrings(bad_mismatch, xg.GenConfig(input_path=Path("x.xcstrings")))

        bad_hole = {
            "sourceLanguage": "en",
            "strings": {
                "bad.hole": {
                    "localizations": {
                        "en": {"stringUnit": {"value": "%2$@"}},
                        "ru": {"stringUnit": {"value": "%2$@"}},
                    }
                }
            },
        }
        with self.assertRaises(xg.CatalogError):
            xg.parse_xcstrings(bad_hole, xg.GenConfig(input_path=Path("x.xcstrings")))

    def test_renders_goose_and_ts_with_prefix_filters(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            xc = root / "Localizable.xcstrings"
            xc.write_text(json.dumps(SAMPLE_XCSTRINGS), encoding="utf-8")
            # Complete app.greeting for ar so strict passes cleanly
            data = json.loads(xc.read_text(encoding="utf-8"))
            data["strings"]["app.greeting"]["localizations"]["ar"] = {
                "stringUnit": {"state": "translated", "value": "مرحبا %1$@ (%2$lld%%)"}
            }
            xc.write_text(json.dumps(data), encoding="utf-8")

            out_goose = root / "catalog_gen.goose"
            out_ts = root / "ts_out"
            rc = xg.main([
                "--input",
                str(xc),
                "--locales",
                "en,ru,ar",
                "--namespace",
                "demo",
                "--goose-exclude-prefix",
                "webapp.",
                "--ts-include-prefix",
                "webapp.",
                "--ts-shared-key",
                "files.count",
                "--out-goose",
                str(out_goose),
                "--out-ts-dir",
                str(out_ts),
                "--emit-ts-runtime",
                "--strict",
            ])
            self.assertEqual(rc, 0)
            g_text = out_goose.read_text(encoding="utf-8")
            self.assertIn("namespace demo;", g_text)
            self.assertIn("enum Locale {", g_text)
            self.assertIn("PLURAL_AR: const u8[:][6]", g_text)
            self.assertIn("l10n::select_plural_at(PLURAL_AR[..], idx, \"ar\", count)", g_text)
            self.assertNotIn("WebappOnly", g_text)

            ts_types = (out_ts / "types_gen.ts").read_text(encoding="utf-8")
            self.assertIn("readonly [string, string, string, string, string, string];", ts_types)
            self.assertIn('"webapp.only": readonly [string];', ts_types)
            self.assertIn('"files.count": readonly [number];', ts_types)
            self.assertNotIn('"app.greeting"', ts_types)
            self.assertTrue((out_ts / "runtime_gen.ts").exists())

            rc_check = xg.main([
                "--input",
                str(xc),
                "--locales",
                "en,ru,ar",
                "--namespace",
                "demo",
                "--goose-exclude-prefix",
                "webapp.",
                "--ts-include-prefix",
                "webapp.",
                "--ts-shared-key",
                "files.count",
                "--out-goose",
                str(out_goose),
                "--out-ts-dir",
                str(out_ts),
                "--emit-ts-runtime",
                "--strict",
                "--check",
            ])
            self.assertEqual(rc_check, 0)


if __name__ == "__main__":
    unittest.main()
