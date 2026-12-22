import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import wordfreq

from engine.benchmark import FIXTURES, SETS, fixtures, preserved
from engine.converter import Span, candidates, convert
from engine.scoring import Scorer
from engine.worker import handle


class EngineTests(unittest.TestCase):
    scorer = Scorer()

    def render(self, source, rules=None):
        return "".join(s.value for s in convert(source, rules or {}, self.scorer))

    def test_all_references(self):
        fixes = 0
        correct = []
        misses = []
        for name in SETS:
            exact = 0
            for i, row in enumerate(fixtures(name), 1):
                with self.subTest(split=name, case=i):
                    spans = convert(row["source"], {}, self.scorer)
                    output = "".join(s.value for s in spans)
                    self.assertEqual(output, row["prototype"])
                    self.assertEqual("".join(s.source for s in spans), row["source"])
                    exact += output == row["expected"]
                    if row.get("keep") and not preserved(spans, row):
                        misses.append((name, i))
                    if row.get("draft", output) != output == row["expected"]:
                        fixes += 1
            correct.append(exact)
        self.assertEqual(correct, [38, 23, 27, 21])
        self.assertEqual(fixes, 6)
        self.assertEqual(misses, [("cases", 31), ("cases", 43), ("mixed", 14)])

    def test_dictionary(self):
        rules = {"zabil": dict(mode="prefer", value="забыл"),
                 "šas": dict(mode="replace", value="щас"),
                 "GitHub": dict(mode="keep"), "privet": dict(mode="keep")}
        self.assertEqual(self.render("ya zabil password", rules), "я забыл password")
        self.assertEqual(self.render("on zabil gol", rules), "он забил гол")
        self.assertEqual(self.render("GitHub šas privet", rules), "GitHub щас privet")
        self.assertEqual(self.render("privet"), "привет")
        self.assertEqual(self.render("my kupili ugol dlya grilya",
                         {"ugol": dict(mode="replace", value="угол")}), "мы купили угол для гриля")

    def test_literals(self):
        opaque = ("  \r\nПривет 🙂 5.3 v2 @privet #privet foo_privet \t"
                  "https://example.test/privet?a=b www.site.test/privet "
                  "privet@site.com `privet` ```privet\nprivet``` don't I'm")
        self.assertEqual(self.render("privet" + opaque, {"privet": dict(mode="replace", value="тест")}),
                         "тест" + opaque)
        self.assertEqual(self.render("'privet' “kak dela?” den’"), "'привет' “как дела?” день")
        self.assertEqual(self.render("shkola škola ya ja"), "школа школа я я")

    def test_bounded_context_and_literal_masks(self):
        source = "[MASK] " + "привет " * 400 + "my kupili ugol dlya grilya"
        output = self.render(source)
        # A long run of unrelated words can change the odds. Check that the
        # occurrence was actually scored and nothing outside it was altered.
        self.assertEqual(self.scorer.last_count, 1)
        self.assertTrue(output.startswith("[MASK] " + "привет " * 400))
        self.assertRegex(output, r"мы купили уголь? для гриля$")
        self.assertEqual(self.render("[MASK] my kupili ugol dlya grilya"),
                         "[MASK] мы купили уголь для гриля")
        self.assertEqual(self.render("привет " * 400 + "\nmy kupili ugol dlya grilya"),
                         "привет " * 400 + "\nмы купили уголь для гриля")
        self.render("ugol " * 9)
        self.assertEqual(self.scorer.last_count, 9)

    def test_no_model_for_simple_input(self):
        with tempfile.TemporaryDirectory() as path:
            scorer = Scorer(Path(path))
            convert("privet, kak dela?", {}, scorer)
            self.assertIsNone(scorer.model)
            with self.assertRaises(Exception):
                convert("my kupili ugol dlya grilya", {}, scorer)
        scorer = Scorer()
        with patch.object(scorer, "load", side_effect=FileNotFoundError):
            with self.assertRaises(FileNotFoundError):
                convert("my kupili ugol dlya grilya", {}, scorer)
        self.assertEqual(candidates.cache_info().currsize, 0)
        self.assertFalse(wordfreq._wf_cache)

    def test_limits(self):
        for source in ["я" * 8193, "a " * 513]:
            with self.assertRaisesRegex(ValueError, "too_large"):
                self.render(source)

    def test_worker(self):
        contract = json.loads((FIXTURES / "worker.json").read_text())
        self.assertEqual(handle(contract["request"], self.scorer), contract["response"])
        lines = [contract["request"], dict(contract["request"], id="next", text="privet\nprivet"),
                 dict(contract["request"], text="SENSITIVE", version=2)]
        proc = subprocess.run([sys.executable, "-m", "engine.worker"],
                              input="".join(json.dumps(line) + "\n" for line in lines),
                              capture_output=True, text=True, timeout=20, check=True)
        replies = [json.loads(line) for line in proc.stdout.splitlines()]
        self.assertEqual(replies[0], contract["response"])
        self.assertEqual(replies[1]["text"], "привет\nпривет")
        self.assertEqual(replies[2]["error"], "protocol")
        self.assertNotIn("SENSITIVE", proc.stdout + proc.stderr)

    def test_detect_moved_text(self):
        edited = [Span("ya", "я", True), Span(" ", " ", False),
                  Span("ok", "ок", True), Span(" ", " ", False), Span("ok", "ok", True)]
        self.assertFalse(preserved(edited, {"source": "ya ok ok", "keep": ["ok"]}))
