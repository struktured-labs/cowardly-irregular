#!/usr/bin/env python3
"""Selftest for tools/playtest_to_gut.py; no Godot required."""
import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

import playtest_to_gut as bridge


class BridgeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        maps = self.root / "src/maps/dungeons"
        maps.mkdir(parents=True)
        (maps / "Ice.gd").write_text(
            'extends DragonCave\nfunc _init():\n\tcave_id = "ice"\n\tfloor_layouts = {\n'
            '\t\t1: [\n\t\t\t"MMMMM",\n\t\t\t"MijjM",\n\t\t\t"MMjlM",\n\t\t\t"MMUMM",\n\t\t],\n'
            '\t\t2: [\n\t\t\t"MMMMM",\n\t\t\t"MD..M",\n\t\t\t"M...M",\n\t\t\t"MM..M",\n\t\t],\n'
            '\t}\n'
        )
        self.run = self.root / "run"
        (self.run / "telemetry").mkdir(parents=True)
        self.meta = {
            "id": "run-1", "build_sha": "abc1234", "seed": None,
            "command": "/home/private/command",
            "bugs": [{"severity": "minor", "description": "visual overlap"}],
        }
        self.events = [
            {"kind": "floor_settled", "map": "ice", "floor": 1, "gold": 42, "at": "Vector2i(1, 1)",
             "party": {"members": [{"name": "Fighter", "job": "fighter", "hp": 10, "max_hp": 12, "mp": 2, "level": 3}]}},
            {"kind": "puzzle", "map": "ice", "floor": 1, "switches": {"sw0": True}},
            {"kind": "hb", "map": "ice", "floor": 1, "gold": 42, "user": "/home/private/user"},
            {"kind": "ice_slide", "map": "ice", "floor": 1, "from": "Vector2i(1, 1)", "landing": "Vector2i(2, 1)", "at": "Vector2i(2, 1)"},
            {"kind": "ice_slide", "map": "ice", "floor": 2, "from": "Vector2i(2, 1)", "landing": "Vector2i(2, 3)", "at": "Vector2i(2, 3)"},
            {"kind": "global_watchdog", "map": "ice", "floor": 2},
        ]
        self.write()

    def write(self, legacy=False):
        (self.run / "run.json").write_text(json.dumps(self.meta))
        path = self.run / ("telemetry.jsonl" if legacy else "telemetry/events.jsonl")
        path.write_text("".join(json.dumps(e) + "\n" for e in self.events))

    def cli(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = bridge.main([str(a) for a in args] + ["--root", str(self.root)])
        return rc, out.getvalue(), err.getvalue()

    def fixture(self, name="sample"):
        return json.loads((self.root / f"test/fixtures/playtest/{name}.json").read_text())

    def test_transition_uses_authored_arrival_not_buggy_observation(self):
        self.assertEqual(self.cli(self.run, "--name", "sample", "--adapter", "dungeon")[0], 0)
        c = self.fixture()["cases"][0]
        self.assertEqual(c["start"], {"map": "ice", "floor": 1, "tile": [2, 1], "switches": {"sw0": True}})
        self.assertEqual([s["action"] for s in c["steps"]], ["ui_right", "ui_down"])
        self.assertEqual(c["steps"][0]["expect"], {"floor": 1, "tile": [2, 1], "can_move": True})
        self.assertEqual(c["steps"][1]["expect"], {"floor": 2, "tile": [1, 1], "can_move": True})
        self.assertNotIn("seed", c["source"])
        self.assertLess(len((self.root / "test/unit/test_playtest_sample_regression.gd").read_text().splitlines()), 20)

    def test_fixed_transition_recording_converts_identically(self):
        before = bridge.extract(*bridge.load_run(self.run), "dungeon", self.root)
        self.events[4]["at"] = "Vector2i(1, 1)"
        self.write()
        self.assertEqual(before, bridge.extract(*bridge.load_run(self.run), "dungeon", self.root))

    def test_save_legacy_and_privacy(self):
        (self.run / "telemetry/events.jsonl").unlink()
        self.meta["seed"] = 7
        self.write(legacy=True)
        self.assertEqual(self.cli(self.run / "telemetry.jsonl", "--name", "sample", "--adapter", "save")[0], 0)
        c = self.fixture()["cases"][0]
        self.assertEqual(c["gold"], 42)
        self.assertEqual(c["party"][0]["hp"], 10)
        self.assertEqual(c["source"]["seed"], 7)
        self.assertNotIn("/home/private", json.dumps(self.fixture()))

    def test_explicit_finding_and_determinism(self):
        case = bridge.extract(*bridge.load_run(self.run), "dungeon", self.root)[0]
        case.pop("source")
        finding = self.root / "finding.json"
        finding.write_text(json.dumps({"id": "finding-1", "bugs": [{"description": "x", "replay": case}]}))
        self.assertEqual(self.cli(finding, "--name", "sample")[0], 0)
        first = (self.root / "test/fixtures/playtest/sample.json").read_bytes()
        self.assertEqual(self.cli(finding, "--name", "sample", "--force")[0], 0)
        self.assertEqual(first, (self.root / "test/fixtures/playtest/sample.json").read_bytes())
        self.assertEqual(self.fixture()["cases"][0]["source"]["run"], "finding-1")

    def test_listing_does_not_write(self):
        rc, out, _ = self.cli(self.run, "--list")
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["anomalies"], {"global_watchdog": 1})
        self.assertFalse(data["findings"][0]["replayable"])
        self.assertFalse((self.root / "test").exists())

    def test_rejects_invalid_or_unsupported_input_without_writing(self):
        self.assertEqual(self.cli(self.run, "--name", "../escape")[0], 2)
        self.assertEqual(self.cli(self.run, "--name", "sample", "--case", "missing")[0], 2)
        bad = self.root / "bad.json"
        bad.write_text(json.dumps({"replay": [{"adapter": "dungeon", "start": {"map": "ice", "floor": 1, "tile": [2, 1]},
                                              "steps": [{"action": "ui_down", "expect": {}}]}]}))
        self.assertEqual(self.cli(bad, "--name", "sample")[0], 2)
        self.events = [{"kind": "hb"}]
        self.write()
        self.assertEqual(self.cli(self.run, "--name", "sample")[0], 2)
        with (self.run / "telemetry/events.jsonl").open("a") as f:
            f.write("{broken\n")
        rc, _, err = self.cli(self.run, "--name", "sample")
        self.assertEqual(rc, 2)
        self.assertIn(":2:", err)
        self.assertFalse((self.root / "test").exists())

    def test_does_not_overwrite_existing_test(self):
        self.assertEqual(self.cli(self.run, "--name", "sample")[0], 0)
        path = self.root / "test/unit/test_playtest_sample_regression.gd"
        path.write_text("# edited\n")
        self.assertEqual(self.cli(self.run, "--name", "sample")[0], 2)
        self.assertEqual(path.read_text(), "# edited\n")

    def test_committed_fixtures_are_valid(self):
        for path in sorted((bridge.ROOT / "test/fixtures/playtest").glob("*.json")):
            data = json.loads(path.read_text())
            self.assertEqual(data["schema"], 1)
            bridge.validate(data["cases"], bridge.ROOT)
            test = bridge.ROOT / "test/unit" / f"test_playtest_{path.stem}_regression.gd"
            self.assertEqual(test.read_text(), bridge.render_test(path.stem))


if __name__ == "__main__":
    unittest.main(verbosity=2)
